package com.gamescrcpy.server.device;

import com.gamescrcpy.protocol.Messages.DeviceTelemetry;
import com.gamescrcpy.server.Log;
import com.gamescrcpy.server.ThreadPriority;
import java.io.IOException;
import java.util.concurrent.Executors;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;

public final class DeviceTelemetrySampler implements AutoCloseable {

    public interface Power {
        PowerReading read();
    }

    public interface Thermals {
        ThermalReading read();
    }

    public interface CpuFreq {
        CpuFreqReading read();
    }

    public interface MemInfo {
        String read() throws IOException;
    }

    public interface NetDev {
        String read() throws IOException;
    }

    public interface PeakRefresh {
        long readMilliHz();
    }

    public interface Clock {
        long nowMs();
    }

    public interface Sink {
        void send(DeviceTelemetry telemetry);
    }

    public record PowerReading(long currentMicroA, long voltageMv) {
    }

    public record ThermalReading(int cpuDeciC, int gpuDeciC, int batteryDeciC, int skinDeciC) {
    }

    public record CpuFreqReading(long maxKhz, long avgKhz) {
    }

    public record RamUsage(long totalKb, long usedKb) {
    }

    public record NetSample(long rxBytes, long txBytes, long timeMs) {
    }

    public record NetRates(long rxBytesPerSec, long txBytesPerSec) {
    }

    private final DeviceStatusSampler.Battery battery;
    private final DeviceStatusSampler.CpuTimes cpu;
    private final Power power;
    private final Thermals thermals;
    private final CpuFreq cpuFreq;
    private final MemInfo memInfo;
    private final NetDev netDev;
    private final PeakRefresh peakRefresh;
    private final Clock clock;
    private final Sink sink;

    private final ScheduledExecutorService timer = Executors.newSingleThreadScheduledExecutor(task -> {
        final Thread thread = new Thread(ThreadPriority.atDefault(task), "gs-telemetry");
        thread.setDaemon(true);
        return thread;
    });

    private ScheduledFuture<?> running;
    private int periodMs;
    private long generation;
    private DeviceStatusSampler.CpuSample previousCpu;
    private NetSample previousNet;
    private boolean cpuWarned;
    private boolean memWarned;
    private boolean netWarned;

    public DeviceTelemetrySampler(DeviceStatusSampler.Battery battery, DeviceStatusSampler.CpuTimes cpu,
                                  Power power, Thermals thermals, CpuFreq cpuFreq, MemInfo memInfo,
                                  NetDev netDev, PeakRefresh peakRefresh, Clock clock, Sink sink) {
        this.battery = battery;
        this.cpu = cpu;
        this.power = power;
        this.thermals = thermals;
        this.cpuFreq = cpuFreq;
        this.memInfo = memInfo;
        this.netDev = netDev;
        this.peakRefresh = peakRefresh;
        this.clock = clock;
        this.sink = sink;
    }

    public synchronized void subscribe(boolean on, int newPeriodMs) {
        if (!on) {
            stop();
            return;
        }
        if (running != null && newPeriodMs == periodMs) {
            return;
        }
        final long firstDelay = running != null ? newPeriodMs : 0;
        if (running != null) {
            running.cancel(false);
        } else {
            previousCpu = null;
            previousNet = null;
        }
        final long scheduled = ++generation;
        periodMs = newPeriodMs;
        try {
            running = timer.scheduleWithFixedDelay(() -> report(scheduled), firstDelay, newPeriodMs,
                    TimeUnit.MILLISECONDS);
        } catch (RejectedExecutionException e) {
            running = null;
            Log.w("the phone's telemetry cannot be sampled any more", e);
        }
    }

    public synchronized void stop() {
        ++generation;
        if (running != null) {
            running.cancel(false);
            running = null;
        }
        previousCpu = null;
        previousNet = null;
    }

    @Override
    public void close() {
        stop();
        timer.shutdownNow();
    }

    synchronized DeviceTelemetry sample() {
        final DeviceTelemetry out = new DeviceTelemetry();
        final DeviceStatusSampler.BatteryReading batteryReading = battery != null ? battery.read() : null;
        if (batteryReading != null && batteryReading.present()) {
            out.batteryPercent = DeviceStatusSampler.batteryPercent(batteryReading.level(), batteryReading.scale());
            out.charging = DeviceStatusSampler.charging(batteryReading.status(), batteryReading.plugged());
            out.batteryTempDeciC = DeviceStatusSampler.temperatureDeciC(batteryReading.temperature());
        }
        final PowerReading powerReading = power != null ? power.read() : null;
        if (powerReading != null) {
            out.batteryCurrentMicroA = powerReading.currentMicroA();
            out.batteryVoltageMv = clampU32(powerReading.voltageMv());
        }
        final ThermalReading thermalReading = thermals != null ? thermals.read() : null;
        if (thermalReading != null) {
            out.cpuTempDeciC = DeviceStatusSampler.temperatureDeciC(thermalReading.cpuDeciC());
            out.gpuTempDeciC = DeviceStatusSampler.temperatureDeciC(thermalReading.gpuDeciC());
            out.skinTempDeciC = DeviceStatusSampler.temperatureDeciC(thermalReading.skinDeciC());
            if (out.batteryTempDeciC == DeviceTelemetry.UNKNOWN_TEMPERATURE) {
                out.batteryTempDeciC = DeviceStatusSampler.temperatureDeciC(thermalReading.batteryDeciC());
            }
        }
        final DeviceStatusSampler.CpuSample currentCpu = readCpuSample();
        out.cpuPermille = DeviceStatusSampler.cpuPermille(previousCpu, currentCpu);
        previousCpu = currentCpu;

        final CpuFreqReading freqReading = cpuFreq != null ? cpuFreq.read() : null;
        if (freqReading != null) {
            out.cpuFreqKhz = clampU32(freqReading.maxKhz());
            out.cpuAvgFreqKhz = clampU32(freqReading.avgKhz());
        }

        final RamUsage ram = readRamUsage();
        if (ram != null) {
            out.ramTotalKb = ram.totalKb();
            out.ramUsedKb = ram.usedKb();
        }

        if (peakRefresh != null) {
            out.peakRefreshMilliHz = clampU32(peakRefresh.readMilliHz());
        }

        final NetSample currentNet = readNetSample();
        final NetRates rates = netRates(previousNet, currentNet);
        out.netRxBytesPerSec = rates.rxBytesPerSec();
        out.netTxBytesPerSec = rates.txBytesPerSec();
        previousNet = currentNet;
        return out;
    }

    public static RamUsage parseMemInfo(String text) {
        if (text == null || text.isEmpty()) {
            return null;
        }
        long total = -1;
        long available = -1;
        long free = 0;
        long buffers = 0;
        long cached = 0;
        boolean hasFree = false;
        for (String line : text.split("\\R")) {
            final int colon = line.indexOf(':');
            if (colon <= 0) {
                continue;
            }
            final String key = line.substring(0, colon).trim();
            final long kb = parseFirstLong(line.substring(colon + 1));
            if (kb < 0) {
                continue;
            }
            switch (key) {
                case "MemTotal" -> total = kb;
                case "MemAvailable" -> available = kb;
                case "MemFree" -> {
                    free = kb;
                    hasFree = true;
                }
                case "Buffers" -> buffers = kb;
                case "Cached" -> cached = kb;
                default -> {
                }
            }
        }
        if (total <= 0) {
            return null;
        }
        final long effectiveAvailable;
        if (available >= 0) {
            effectiveAvailable = available;
        } else if (hasFree) {
            effectiveAvailable = free + buffers + cached;
        } else {
            return null;
        }
        final long clampedAvailable = Math.min(total, Math.max(0, effectiveAvailable));
        return new RamUsage(total, total - clampedAvailable);
    }

    public static NetSample parseNetDev(String text, long nowMs) {
        if (text == null || text.isEmpty()) {
            return null;
        }
        long rxTotal = 0;
        long txTotal = 0;
        boolean any = false;
        for (String rawLine : text.split("\\R")) {
            final int colon = rawLine.indexOf(':');
            if (colon <= 0) {
                continue;
            }
            final String iface = rawLine.substring(0, colon).trim();
            if (iface.isEmpty() || iface.equals("lo")) {
                continue;
            }
            final String[] cols = rawLine.substring(colon + 1).trim().split("\\s+");
            if (cols.length < 9) {
                continue;
            }
            try {
                final long rx = Long.parseLong(cols[0]);
                final long tx = Long.parseLong(cols[8]);
                if (rx >= 0 && tx >= 0) {
                    rxTotal += rx;
                    txTotal += tx;
                    any = true;
                }
            } catch (NumberFormatException ignored) {
            }
        }
        return any ? new NetSample(rxTotal, txTotal, nowMs) : null;
    }

    public static NetRates netRates(NetSample before, NetSample after) {
        if (before == null || after == null) {
            return new NetRates(DeviceTelemetry.UNKNOWN_NET_RATE, DeviceTelemetry.UNKNOWN_NET_RATE);
        }
        final long elapsedMs = after.timeMs() - before.timeMs();
        final long rxDelta = after.rxBytes() - before.rxBytes();
        final long txDelta = after.txBytes() - before.txBytes();
        if (elapsedMs <= 0 || rxDelta < 0 || txDelta < 0) {
            return new NetRates(DeviceTelemetry.UNKNOWN_NET_RATE, DeviceTelemetry.UNKNOWN_NET_RATE);
        }
        final long rxRate = Math.min(DeviceTelemetry.UNKNOWN_NET_RATE - 1, (rxDelta * 1000L + elapsedMs / 2) / elapsedMs);
        final long txRate = Math.min(DeviceTelemetry.UNKNOWN_NET_RATE - 1, (txDelta * 1000L + elapsedMs / 2) / elapsedMs);
        return new NetRates(rxRate, txRate);
    }

    public static CpuFreqReading summarizeFreqs(long[] khzValues) {
        if (khzValues == null || khzValues.length == 0) {
            return new CpuFreqReading(DeviceTelemetry.UNKNOWN_FREQ_KHZ, DeviceTelemetry.UNKNOWN_FREQ_KHZ);
        }
        long max = 0;
        long sum = 0;
        int count = 0;
        for (long value : khzValues) {
            if (value <= 0) {
                continue;
            }
            max = Math.max(max, value);
            sum += value;
            ++count;
        }
        if (count == 0) {
            return new CpuFreqReading(DeviceTelemetry.UNKNOWN_FREQ_KHZ, DeviceTelemetry.UNKNOWN_FREQ_KHZ);
        }
        return new CpuFreqReading(max, (sum + count / 2) / count);
    }

    private static long parseFirstLong(String value) {
        final String trimmed = value.trim();
        if (trimmed.isEmpty()) {
            return -1;
        }
        int end = 0;
        while (end < trimmed.length() && Character.isDigit(trimmed.charAt(end))) {
            ++end;
        }
        if (end == 0) {
            return -1;
        }
        try {
            return Long.parseLong(trimmed.substring(0, end));
        } catch (NumberFormatException e) {
            return -1;
        }
    }

    private static long clampU32(long value) {
        if (value <= 0) {
            return 0L;
        }
        return Math.min(value, 0xFFFF_FFFFL);
    }

    private void report(long scheduled) {
        try {
            final DeviceTelemetry sample;
            synchronized (this) {
                if (scheduled != generation) {
                    return;
                }
                sample = sample();
            }
            sink.send(sample);
        } catch (RuntimeException e) {
            Log.w("cannot report the phone's telemetry", e);
        }
    }

    private DeviceStatusSampler.CpuSample readCpuSample() {
        if (cpu == null) {
            return null;
        }
        try {
            final DeviceStatusSampler.CpuSample parsed = DeviceStatusSampler.parseCpu(cpu.read());
            if (parsed == null) {
                warnCpu("the CPU use cannot be read from /proc/stat", null);
            }
            return parsed;
        } catch (IOException | RuntimeException e) {
            warnCpu("the CPU use cannot be read from /proc/stat", e);
            return null;
        }
    }

    private RamUsage readRamUsage() {
        if (memInfo == null) {
            return null;
        }
        try {
            return parseMemInfo(memInfo.read());
        } catch (IOException | RuntimeException e) {
            if (!memWarned) {
                memWarned = true;
                Log.w("the RAM usage cannot be read from /proc/meminfo", e);
            }
            return null;
        }
    }

    private NetSample readNetSample() {
        if (netDev == null || clock == null) {
            return null;
        }
        try {
            return parseNetDev(netDev.read(), clock.nowMs());
        } catch (IOException | RuntimeException e) {
            if (!netWarned) {
                netWarned = true;
                Log.w("the network counters cannot be read from /proc/net/dev", e);
            }
            return null;
        }
    }

    private void warnCpu(String message, Exception cause) {
        if (cpuWarned) {
            return;
        }
        cpuWarned = true;
        if (cause == null) {
            Log.w(message);
        } else {
            Log.w(message, cause);
        }
    }
}
