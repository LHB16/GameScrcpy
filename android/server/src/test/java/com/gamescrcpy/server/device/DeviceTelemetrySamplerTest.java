package com.gamescrcpy.server.device;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.gamescrcpy.protocol.Messages.DeviceTelemetry;
import com.gamescrcpy.server.device.DeviceStatusSampler.BatteryReading;
import com.gamescrcpy.server.device.DeviceTelemetrySampler.CpuFreqReading;
import com.gamescrcpy.server.device.DeviceTelemetrySampler.NetRates;
import com.gamescrcpy.server.device.DeviceTelemetrySampler.NetSample;
import com.gamescrcpy.server.device.DeviceTelemetrySampler.PowerReading;
import com.gamescrcpy.server.device.DeviceTelemetrySampler.RamUsage;
import com.gamescrcpy.server.device.DeviceTelemetrySampler.ThermalReading;
import java.io.IOException;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import org.junit.jupiter.api.Test;

class DeviceTelemetrySamplerTest {

    @Test
    void parseMemInfoUsesMemAvailableWhenPresent() {
        final String text = "MemTotal:       12000000 kB\n"
                + "MemFree:          500000 kB\n"
                + "MemAvailable:    4500000 kB\n"
                + "Buffers:          100000 kB\n"
                + "Cached:          1000000 kB\n";
        final RamUsage ram = DeviceTelemetrySampler.parseMemInfo(text);
        assertNotNull(ram);
        assertEquals(12_000_000L, ram.totalKb());
        assertEquals(7_500_000L, ram.usedKb());
    }

    @Test
    void parseMemInfoFallsBackToFreeBuffersCached() {
        final String text = "MemTotal:        8000000 kB\n"
                + "MemFree:         1000000 kB\n"
                + "Buffers:          200000 kB\n"
                + "Cached:          1800000 kB\n";
        final RamUsage ram = DeviceTelemetrySampler.parseMemInfo(text);
        assertNotNull(ram);
        assertEquals(8_000_000L, ram.totalKb());
        assertEquals(5_000_000L, ram.usedKb());
    }

    @Test
    void parseMemInfoRejectsMissingTotal() {
        assertNull(DeviceTelemetrySampler.parseMemInfo("MemFree: 100 kB\n"));
        assertNull(DeviceTelemetrySampler.parseMemInfo(""));
        assertNull(DeviceTelemetrySampler.parseMemInfo(null));
    }

    @Test
    void parseNetDevSkipsLoopbackAndSumsInterfaces() {
        final String text = "Inter-|   Receive | Transmit\n"
                + " face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets\n"
                + "    lo: 999999 10 0 0 0 0 0 0 888888 10 0 0 0 0 0 0\n"
                + " wlan0: 1000 10 0 0 0 0 0 0 2000 10 0 0 0 0 0 0\n"
                + "rmnet0: 500 5 0 0 0 0 0 0 300 3 0 0 0 0 0 0\n";
        final NetSample sample = DeviceTelemetrySampler.parseNetDev(text, 1000);
        assertNotNull(sample);
        assertEquals(1500L, sample.rxBytes());
        assertEquals(2300L, sample.txBytes());
        assertEquals(1000L, sample.timeMs());
    }

    @Test
    void netRatesComputeDeltaAndHandleInvalidSamples() {
        final NetRates first = DeviceTelemetrySampler.netRates(null, new NetSample(100, 200, 1000));
        assertEquals(DeviceTelemetry.UNKNOWN_NET_RATE, first.rxBytesPerSec());
        assertEquals(DeviceTelemetry.UNKNOWN_NET_RATE, first.txBytesPerSec());

        final NetRates ok = DeviceTelemetrySampler.netRates(
                new NetSample(1000, 2000, 1000),
                new NetSample(2000, 2500, 1500));
        assertEquals(2000L, ok.rxBytesPerSec());
        assertEquals(1000L, ok.txBytesPerSec());

        final NetRates reversed = DeviceTelemetrySampler.netRates(
                new NetSample(2000, 2000, 1000),
                new NetSample(1000, 2500, 1500));
        assertEquals(DeviceTelemetry.UNKNOWN_NET_RATE, reversed.rxBytesPerSec());
    }

    @Test
    void summarizeFreqsCalculatesMaxAndRoundedMean() {
        final CpuFreqReading reading = DeviceTelemetrySampler.summarizeFreqs(new long[]{1_000_000, 2_000_000, 2_500_000});
        assertEquals(2_500_000L, reading.maxKhz());
        assertEquals(1_833_333L, reading.avgKhz());

        final CpuFreqReading empty = DeviceTelemetrySampler.summarizeFreqs(new long[]{0, -1});
        assertEquals(DeviceTelemetry.UNKNOWN_FREQ_KHZ, empty.maxKhz());
        assertEquals(DeviceTelemetry.UNKNOWN_FREQ_KHZ, empty.avgKhz());
    }

    @Test
    void sampleCollectsAllTelemetryFieldsAndResetsOnStop() {
        final AtomicInteger step = new AtomicInteger();
        final AtomicLong now = new AtomicLong(1000);
        final String[] cpuLines = {
            "cpu  100 0 100 800 0 0 0 0",
            "cpu  200 0 200 1100 0 0 0 0",
            "cpu  300 0 300 1400 0 0 0 0",
        };
        final String[] netLines = {
            "wlan0: 1000 0 0 0 0 0 0 0 2000 0 0 0 0 0 0 0\n",
            "wlan0: 2000 0 0 0 0 0 0 0 2500 0 0 0 0 0 0 0\n",
            "wlan0: 4000 0 0 0 0 0 0 0 3000 0 0 0 0 0 0 0\n",
        };
        try (DeviceTelemetrySampler sampler = new DeviceTelemetrySampler(
                () -> new BatteryReading(true, 75, 100, 2, 1, 355),
                () -> cpuLines[Math.min(step.get(), cpuLines.length - 1)],
                () -> new PowerReading(2_400_000L, 4_150L),
                () -> new ThermalReading(520, 480, 355, 370),
                () -> new CpuFreqReading(2_800_000L, 1_900_000L),
                () -> "MemTotal: 10000000 kB\nMemAvailable: 4000000 kB\n",
                () -> netLines[Math.min(step.get(), netLines.length - 1)],
                () -> 120_000L,
                now::get,
                ignored -> {
                })) {
            final DeviceTelemetry first = sampler.sample();
            assertEquals(75, first.batteryPercent);
            assertTrue(first.charging);
            assertEquals(355, first.batteryTempDeciC);
            assertEquals(2_400_000L, first.batteryCurrentMicroA);
            assertEquals(4_150L, first.batteryVoltageMv);
            assertEquals(520, first.cpuTempDeciC);
            assertEquals(480, first.gpuTempDeciC);
            assertEquals(370, first.skinTempDeciC);
            assertEquals(DeviceTelemetry.UNKNOWN_CPU, first.cpuPermille);
            assertEquals(2_800_000L, first.cpuFreqKhz);
            assertEquals(1_900_000L, first.cpuAvgFreqKhz);
            assertEquals(10_000_000L, first.ramTotalKb);
            assertEquals(6_000_000L, first.ramUsedKb);
            assertEquals(120_000L, first.peakRefreshMilliHz);
            assertEquals(DeviceTelemetry.UNKNOWN_NET_RATE, first.netRxBytesPerSec);
            assertTrue(first.isValid());

            step.set(1);
            now.set(1500);
            final DeviceTelemetry second = sampler.sample();
            assertEquals(400, second.cpuPermille);
            assertEquals(2_000L, second.netRxBytesPerSec);
            assertEquals(1_000L, second.netTxBytesPerSec);
            assertTrue(second.isValid());

            sampler.stop();
            step.set(2);
            now.set(2000);
            final DeviceTelemetry afterStop = sampler.sample();
            assertEquals(DeviceTelemetry.UNKNOWN_CPU, afterStop.cpuPermille);
            assertEquals(DeviceTelemetry.UNKNOWN_NET_RATE, afterStop.netRxBytesPerSec);
        }
    }
}
