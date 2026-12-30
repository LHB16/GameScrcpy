package com.gamescrcpy.server.wrappers;

import android.content.Intent;
import android.content.IntentFilter;
import android.os.BatteryManager;
import android.os.IInterface;
import com.gamescrcpy.protocol.Messages.DeviceTelemetry;
import com.gamescrcpy.server.device.DeviceTelemetrySampler;
import com.gamescrcpy.server.device.DisplaySnapshot;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.IOException;
import java.lang.reflect.Constructor;
import java.lang.reflect.Method;

public final class TelemetrySources {

    private static final String PROC_MEMINFO = "/proc/meminfo";
    private static final String PROC_NET_DEV = "/proc/net/dev";
    private static final String SYS_CPU = "/sys/devices/system/cpu";
    private static final int MAX_CORES = 64;

    private static final int THERMAL_CPU = 0;
    private static final int THERMAL_GPU = 1;
    private static final int THERMAL_BATTERY = 2;
    private static final int THERMAL_SKIN = 3;

    private static final int PROPERTY_CURRENT_NOW = BatteryManager.BATTERY_PROPERTY_CURRENT_NOW;

    private static final String[] REGISTER_METHODS = {"registerReceiverWithFeature", "registerReceiver"};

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
        final long[] values = new long[MAX_CORES];
        int count = 0;
        for (int core = 0; core < MAX_CORES; ++core) {
            final File file = new File(SYS_CPU + "/cpu" + core + "/cpufreq/scaling_cur_freq");
            if (!file.isFile() || !file.canRead()) {
                continue;
            }
            try (BufferedReader reader = new BufferedReader(new FileReader(file))) {
                final String line = reader.readLine();
                if (line != null) {
                    final long khz = Long.parseLong(line.trim());
                    if (khz > 0) {
                        values[count++] = khz;
                    }
                }
            } catch (IOException | NumberFormatException ignored) {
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
        try {
            final IInterface activities = SystemServices.get("activity", "android.app.IActivityManager");
            final IntentFilter filter = new IntentFilter(Intent.ACTION_BATTERY_CHANGED);
            for (String name : REGISTER_METHODS) {
                final Method register = stickyLookup(activities.getClass(), name);
                if (register != null) {
                    return () -> {
                        try {
                            final Intent sticky = (Intent) register.invoke(activities,
                                    arguments(register.getParameterTypes(), filter));
                            if (sticky == null) {
                                return DeviceTelemetry.UNKNOWN_VOLTAGE;
                            }
                            final int mv = sticky.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0);
                            return mv > 0 ? mv : DeviceTelemetry.UNKNOWN_VOLTAGE;
                        } catch (ReflectiveOperationException | RuntimeException e) {
                            return DeviceTelemetry.UNKNOWN_VOLTAGE;
                        }
                    };
                }
            }
        } catch (PlatformException | RuntimeException ignored) {
        }
        return null;
    }

    private static Method stickyLookup(Class<?> type, String name) {
        for (Method method : type.getMethods()) {
            if (method.getName().equals(name) && method.getReturnType() == Intent.class) {
                int filters = 0;
                boolean ok = true;
                for (Class<?> parameter : method.getParameterTypes()) {
                    if (parameter == IntentFilter.class) {
                        ++filters;
                    } else if (parameter.isPrimitive() && parameter != int.class) {
                        ok = false;
                        break;
                    }
                }
                if (ok && filters == 1) {
                    return method;
                }
            }
        }
        return null;
    }

    private static Object[] arguments(Class<?>[] types, IntentFilter filter) {
        final Object[] values = new Object[types.length];
        boolean named = false;
        for (int i = 0; i < types.length; ++i) {
            final Class<?> type = types[i];
            if (type == IntentFilter.class) {
                values[i] = filter;
            } else if (type == int.class) {
                values[i] = 0;
            } else if (type == String.class) {
                values[i] = named ? null : ProcessEnvironment.SHELL_PACKAGE;
                named = true;
            }
        }
        return values;
    }
}
