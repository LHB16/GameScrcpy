package com.gamescrcpy.server.wrappers;

import android.annotation.SuppressLint;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.BatteryManager;
import android.os.Build;
import android.os.IInterface;
import com.gamescrcpy.protocol.Messages.DeviceTelemetry;
import com.gamescrcpy.server.Log;
import com.gamescrcpy.server.device.DeviceTelemetrySampler;
import com.gamescrcpy.server.device.DisplaySnapshot;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.IOException;
import java.lang.reflect.Constructor;
import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.List;
import java.util.concurrent.atomic.AtomicBoolean;

public final class TelemetrySources {

    private static final String PROC_MEMINFO = "/proc/meminfo";
    private static final String PROC_NET_DEV = "/proc/net/dev";
    private static final String SYS_CPU = "/sys/devices/system/cpu";
    private static final String SYS_POWER_SUPPLY = "/sys/class/power_supply";
    private static final int MAX_CORES = 64;
    private static final int RECEIVER_EXPORTED = 2;
    private static final long MIN_VOLTAGE_MV = 2_000L;
    private static final long MAX_VOLTAGE_MV = 20_000L;
    private static final long MIN_VOLTAGE_UV = 2_000_000L;
    private static final long MAX_VOLTAGE_UV = 20_000_000L;

    private static final int THERMAL_CPU = 0;
    private static final int THERMAL_GPU = 1;
    private static final int THERMAL_BATTERY = 2;
    private static final int THERMAL_SKIN = 3;

    private static final int PROPERTY_CURRENT_NOW = BatteryManager.BATTERY_PROPERTY_CURRENT_NOW;

    private static final String[] REGISTER_METHODS = {"registerReceiverWithFeature", "registerReceiver"};
    private static final AtomicBoolean CPU_FREQ_WARNED = new AtomicBoolean();

    private TelemetrySources() {
    }

    public static DeviceTelemetrySampler.Power createPowerReader() {
        final CurrentReader currentReader = createCurrentReader();
        final VoltageReader voltageReader = createVoltageReader();
        return () -> {
            final long current = currentReader != null ? currentReader.readMicroA() : DeviceTelemetry.UNKNOWN_CURRENT;
            final long voltage = voltageReader != null ? voltageReader.readMv() : DeviceTelemetry.UNKNOWN_VOLTAGE;
            return new DeviceTelemetrySampler.PowerReading(current, voltage);
        };
    }

    public static DeviceTelemetrySampler.Thermals createThermalReader() {
        try {
            final IInterface service = SystemServices.get("thermalservice", "android.os.IThermalService");
            final Class<?> tempClass = Class.forName("android.os.Temperature");
            final Method getType = tempClass.getMethod("getType");
            final Method getValue = tempClass.getMethod("getValue");
            final Method all = service.getClass().getMethod("getCurrentTemperatures");
            return () -> readThermals(service, all, getType, getValue);
        } catch (PlatformException | ReflectiveOperationException | RuntimeException e) {
            return () -> new DeviceTelemetrySampler.ThermalReading(
                    DeviceTelemetry.UNKNOWN_TEMPERATURE,
                    DeviceTelemetry.UNKNOWN_TEMPERATURE,
                    DeviceTelemetry.UNKNOWN_TEMPERATURE,
                    DeviceTelemetry.UNKNOWN_TEMPERATURE);
        }
    }

    public static DeviceTelemetrySampler.CpuFreq createCpuFreqReader() {
        return TelemetrySources::readCpuFreqs;
    }

    public static DeviceTelemetrySampler.PeakRefresh createPeakRefreshReader() {
        return () -> {
            try {
                final DisplaySnapshot snapshot = Displays.get().snapshot(0);
                return snapshot != null ? snapshot.peakRefreshMilliHz() : 0L;
            } catch (PlatformException | RuntimeException e) {
                return 0L;
            }
        };
    }

    public static String readMemInfo() throws IOException {
        return readFileText(PROC_MEMINFO);
    }

    public static String readNetDev() throws IOException {
        return readFileText(PROC_NET_DEV);
    }

    private static String readFileText(String path) throws IOException {
        final StringBuilder out = new StringBuilder(1024);
        try (BufferedReader reader = new BufferedReader(new FileReader(path))) {
            String line;
            while ((line = reader.readLine()) != null) {
                out.append(line).append('\n');
            }
        }
        return out.toString();
    }

    private static DeviceTelemetrySampler.CpuFreqReading readCpuFreqs() {
        final DeviceTelemetrySampler.CpuFreqReading reading = readCpuFreqs(new File(SYS_CPU));
        if (reading.maxKhz() == DeviceTelemetry.UNKNOWN_FREQ_KHZ && CPU_FREQ_WARNED.compareAndSet(false, true)) {
            Log.w("the CPU clock cannot be read from " + SYS_CPU);
        }
        return reading;
    }

    static DeviceTelemetrySampler.CpuFreqReading readCpuFreqs(File cpuDir) {
        final long[] values = new long[MAX_CORES];
        int count = 0;
        for (int core = 0; core < MAX_CORES; ++core) {
            final long khz = readPositiveLong(new File(cpuDir, "cpu" + core + "/cpufreq/scaling_cur_freq"));
            if (khz > 0) {
                values[count++] = khz;
            }
        }
        if (count == 0) {
            final File policyRoot = new File(cpuDir, "cpufreq");
            final File[] policies = policyRoot.listFiles();
            if (policies != null) {
                Arrays.sort(policies, Comparator.comparing(File::getName));
                for (File policy : policies) {
                    if (count >= MAX_CORES || !policy.getName().startsWith("policy")) {
                        continue;
                    }
                    final long khz = readPositiveLong(new File(policy, "scaling_cur_freq"));
                    if (khz > 0) {
                        values[count++] = khz;
                    }
                }
            }
        }
        if (count == 0) {
            return new DeviceTelemetrySampler.CpuFreqReading(DeviceTelemetry.UNKNOWN_FREQ_KHZ,
                    DeviceTelemetry.UNKNOWN_FREQ_KHZ);
        }
        final long[] trimmed = new long[count];
        System.arraycopy(values, 0, trimmed, 0, count);
        return DeviceTelemetrySampler.summarizeFreqs(trimmed);
    }

    static long parseVoltageMv(String text) {
        if (text == null) {
            return DeviceTelemetry.UNKNOWN_VOLTAGE;
        }
        final String trimmed = text.trim();
        if (trimmed.isEmpty()) {
            return DeviceTelemetry.UNKNOWN_VOLTAGE;
        }
        final long raw;
        try {
            raw = Long.parseLong(trimmed);
        } catch (NumberFormatException e) {
            return DeviceTelemetry.UNKNOWN_VOLTAGE;
        }
        if (raw >= MIN_VOLTAGE_UV && raw <= MAX_VOLTAGE_UV) {
            return (raw + 500L) / 1000L;
        }
        if (raw >= MIN_VOLTAGE_MV && raw <= MAX_VOLTAGE_MV) {
            return raw;
        }
        return DeviceTelemetry.UNKNOWN_VOLTAGE;
    }

    static long readVoltageFromSysfs(File powerSupplyDir) {
        if (powerSupplyDir == null || !powerSupplyDir.isDirectory()) {
            return DeviceTelemetry.UNKNOWN_VOLTAGE;
        }
        final String[] direct = {"battery/voltage_now", "bms/voltage_now"};
        for (String relative : direct) {
            final long mv = readVoltageFile(new File(powerSupplyDir, relative));
            if (mv != DeviceTelemetry.UNKNOWN_VOLTAGE) {
                return mv;
            }
        }
        final File[] supplies = powerSupplyDir.listFiles();
        if (supplies == null) {
            return DeviceTelemetry.UNKNOWN_VOLTAGE;
        }
        Arrays.sort(supplies, Comparator.comparing(File::getName));
        for (File supply : supplies) {
            if (!supply.getName().contains("gauge")) {
                continue;
            }
            for (String node : new String[]{"bat_vol_get", "ptim_battery_voltage_get"}) {
                final long mv = readVoltageFile(new File(supply, node));
                if (mv != DeviceTelemetry.UNKNOWN_VOLTAGE) {
                    return mv;
                }
            }
        }
        return DeviceTelemetry.UNKNOWN_VOLTAGE;
    }

    private static long readVoltageFile(File file) {
        final String text = readFirstLine(file);
        return parseVoltageMv(text);
    }

    private static long readPositiveLong(File file) {
        final String line = readFirstLine(file);
        if (line == null) {
            return -1L;
        }
        try {
            final long value = Long.parseLong(line.trim());
            return value > 0 ? value : -1L;
        } catch (NumberFormatException e) {
            return -1L;
        }
    }

    private static String readFirstLine(File file) {
        if (!file.isFile() || !file.canRead()) {
            return null;
        }
        try (BufferedReader reader = new BufferedReader(new FileReader(file))) {
            return reader.readLine();
        } catch (IOException | RuntimeException ignored) {
            return null;
        }
    }

    private static DeviceTelemetrySampler.ThermalReading readThermals(IInterface service, Method all,
                                                                      Method getType, Method getValue) {
        int cpu = DeviceTelemetry.UNKNOWN_TEMPERATURE;
        int gpu = DeviceTelemetry.UNKNOWN_TEMPERATURE;
        int battery = DeviceTelemetry.UNKNOWN_TEMPERATURE;
        int skin = DeviceTelemetry.UNKNOWN_TEMPERATURE;
        try {
            final Object result = all.invoke(service);
            if (result instanceof Object[] items) {
                for (Object item : items) {
                    if (item == null) {
                        continue;
                    }
                    final Object typeObj = getType.invoke(item);
                    final Object valueObj = getValue.invoke(item);
                    if (!(typeObj instanceof Integer type) || !(valueObj instanceof Float celsius)) {
                        continue;
                    }
                    final int deciC = BatteryProperties.deciCelsius(celsius);
                    if (deciC == Integer.MIN_VALUE) {
                        continue;
                    }
                    switch (type) {
                        case THERMAL_CPU -> cpu = cpu == DeviceTelemetry.UNKNOWN_TEMPERATURE ? deciC : Math.max(cpu, deciC);
                        case THERMAL_GPU -> gpu = gpu == DeviceTelemetry.UNKNOWN_TEMPERATURE ? deciC : Math.max(gpu, deciC);
                        case THERMAL_BATTERY -> battery = battery == DeviceTelemetry.UNKNOWN_TEMPERATURE ? deciC : Math.max(battery, deciC);
                        case THERMAL_SKIN -> skin = skin == DeviceTelemetry.UNKNOWN_TEMPERATURE ? deciC : Math.max(skin, deciC);
                        default -> {
                        }
                    }
                }
            }
        } catch (ReflectiveOperationException | RuntimeException ignored) {
        }
        return new DeviceTelemetrySampler.ThermalReading(cpu, gpu, battery, skin);
    }

    private interface CurrentReader {
        long readMicroA();
    }

    private interface VoltageReader {
        long readMv();
    }

    private static CurrentReader createCurrentReader() {
        try {
            final IInterface service = SystemServices.get("batteryproperties", "android.os.IBatteryPropertiesRegistrar");
            final Class<?> propertyClass = Class.forName("android.os.BatteryProperty");
            final Constructor<?> constructor = propertyClass.getDeclaredConstructor();
            final Method getProperty = service.getClass().getMethod("getProperty", int.class, propertyClass);
            final Method getLong = propertyClass.getMethod("getLong");
            return () -> {
                try {
                    final Object property = constructor.newInstance();
                    final int rc = (Integer) getProperty.invoke(service, PROPERTY_CURRENT_NOW, property);
                    if (rc != 0) {
                        return DeviceTelemetry.UNKNOWN_CURRENT;
                    }
                    final Long val = (Long) getLong.invoke(property);
                    return val != null ? val : DeviceTelemetry.UNKNOWN_CURRENT;
                } catch (ReflectiveOperationException | RuntimeException e) {
                    return DeviceTelemetry.UNKNOWN_CURRENT;
                }
            };
        } catch (PlatformException | ReflectiveOperationException | RuntimeException e) {
            return null;
        }
    }

    private static VoltageReader createVoltageReader() {
        final IntentFilter filter = new IntentFilter(Intent.ACTION_BATTERY_CHANGED);
        final List<Method> methods = new ArrayList<>();
        IInterface activities = null;
        String initError = null;
        try {
            activities = SystemServices.get("activity", "android.app.IActivityManager");
            for (String name : REGISTER_METHODS) {
                collectStickyMethods(activities.getClass(), name, methods);
            }
        } catch (PlatformException | RuntimeException e) {
            initError = e.getClass().getSimpleName() + ": " + e.getMessage();
        }
        final IInterface service = activities;
        final String startupProblem = initError;
        final File powerSupplyDir = new File(SYS_POWER_SUPPLY);
        return new VoltageReader() {
            private boolean stickyDisabled;
            private boolean stickyWarned;
            private boolean allWarned;

            @Override
            public long readMv() {
                if (stickyDisabled) {
                    final long sysfsMv = readVoltageFromSysfs(powerSupplyDir);
                    if (sysfsMv != DeviceTelemetry.UNKNOWN_VOLTAGE) {
                        return sysfsMv;
                    }
                }
                final StickyResult sticky = readVoltageSticky(service, methods, filter, startupProblem);
                if (sticky.voltageMv != DeviceTelemetry.UNKNOWN_VOLTAGE) {
                    stickyDisabled = false;
                    return sticky.voltageMv;
                }
                if (!stickyWarned && sticky.problem != null) {
                    stickyWarned = true;
                    Log.w("battery voltage broadcast unavailable (" + sticky.problem + "); trying sysfs fallback");
                }
                final long sysfsMv = readVoltageFromSysfs(powerSupplyDir);
                if (sysfsMv != DeviceTelemetry.UNKNOWN_VOLTAGE) {
                    stickyDisabled = true;
                    return sysfsMv;
                }
                if (!allWarned) {
                    allWarned = true;
                    Log.w("the battery voltage cannot be read from broadcast or " + SYS_POWER_SUPPLY);
                }
                return DeviceTelemetry.UNKNOWN_VOLTAGE;
            }
        };
    }

    private record StickyResult(long voltageMv, String problem) {
    }

    @SuppressLint("UnspecifiedRegisterReceiverFlag")
    private static StickyResult readVoltageSticky(IInterface service, List<Method> methods,
                                                  IntentFilter filter, String startupProblem) {
        String problem = startupProblem;
        if (service != null) {
            for (Method register : methods) {
                final Class<?>[] types = register.getParameterTypes();
                final int[] flagOptions = countIntParams(types) >= 2 && Build.VERSION.SDK_INT >= 33
                        ? new int[]{0, RECEIVER_EXPORTED}
                        : new int[]{0};
                for (int flags : flagOptions) {
                    try {
                        final Intent sticky = (Intent) register.invoke(service, arguments(types, filter, flags));
                        if (sticky == null) {
                            problem = register.getName() + " returned null";
                            continue;
                        }
                        final int mv = sticky.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0);
                        if (mv > 0) {
                            return new StickyResult(mv, null);
                        }
                        problem = register.getName() + " returned EXTRA_VOLTAGE=" + mv;
                    } catch (ReflectiveOperationException | RuntimeException e) {
                        problem = register.getName() + " failed: " + describeError(e);
                    }
                }
            }
        }
        final Context context = ProcessEnvironment.context();
        if (context != null) {
            try {
                final Intent sticky = Build.VERSION.SDK_INT >= 33
                        ? context.registerReceiver(null, filter, Context.RECEIVER_EXPORTED)
                        : context.registerReceiver(null, filter);
                if (sticky != null) {
                    final int mv = sticky.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0);
                    if (mv > 0) {
                        return new StickyResult(mv, null);
                    }
                    problem = "context.registerReceiver returned EXTRA_VOLTAGE=" + mv;
                } else {
                    problem = "context.registerReceiver returned null";
                }
            } catch (RuntimeException e) {
                problem = "context.registerReceiver failed: " + describeError(e);
            }
        }
        return new StickyResult(DeviceTelemetry.UNKNOWN_VOLTAGE, problem != null ? problem : "no sticky reader");
    }

    private static String describeError(Throwable error) {
        final Throwable cause = error.getCause() != null ? error.getCause() : error;
        return cause.getClass().getSimpleName() + ": " + cause.getMessage();
    }

    private static void collectStickyMethods(Class<?> type, String name, List<Method> out) {
        for (Method method : type.getMethods()) {
            if (method.getName().equals(name) && method.getReturnType() == Intent.class && fitsSticky(method)) {
                out.add(method);
            }
        }
    }

    private static boolean fitsSticky(Method method) {
        int filters = 0;
        for (Class<?> parameter : method.getParameterTypes()) {
            if (parameter == IntentFilter.class) {
                ++filters;
            } else if (parameter.isPrimitive() && parameter != int.class) {
                return false;
            }
        }
        return filters == 1;
    }

    private static int countIntParams(Class<?>[] types) {
        int count = 0;
        for (Class<?> type : types) {
            if (type == int.class) {
                ++count;
            }
        }
        return count;
    }

    private static Object[] arguments(Class<?>[] types, IntentFilter filter, int flags) {
        final Object[] values = new Object[types.length];
        final int intTotal = countIntParams(types);
        int intSeen = 0;
        boolean named = false;
        for (int i = 0; i < types.length; ++i) {
            final Class<?> type = types[i];
            if (type == IntentFilter.class) {
                values[i] = filter;
            } else if (type == int.class) {
                ++intSeen;
                values[i] = intTotal >= 2 && intSeen == intTotal ? flags : 0;
            } else if (type == String.class) {
                values[i] = named ? null : ProcessEnvironment.SHELL_PACKAGE;
                named = true;
            }
        }
        return values;
    }
}
