package com.gamescrcpy.server.wrappers;

import static org.junit.jupiter.api.Assertions.assertEquals;

import com.gamescrcpy.protocol.Messages.DeviceTelemetry;
import com.gamescrcpy.server.device.DeviceTelemetrySampler.CpuFreqReading;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

class TelemetrySourcesTest {

    @Test
    void parseVoltageMvHandlesMilliAndMicroVolts() {
        assertEquals(4245L, TelemetrySources.parseVoltageMv("4245\n"));
        assertEquals(4245L, TelemetrySources.parseVoltageMv("4244600"));
        assertEquals(8490L, TelemetrySources.parseVoltageMv("8490000"));
        assertEquals(DeviceTelemetry.UNKNOWN_VOLTAGE, TelemetrySources.parseVoltageMv("0"));
        assertEquals(DeviceTelemetry.UNKNOWN_VOLTAGE, TelemetrySources.parseVoltageMv("-100"));
        assertEquals(DeviceTelemetry.UNKNOWN_VOLTAGE, TelemetrySources.parseVoltageMv("abc"));
        assertEquals(DeviceTelemetry.UNKNOWN_VOLTAGE, TelemetrySources.parseVoltageMv(null));
    }

    @Test
    void readVoltageFromSysfsPrefersBatteryThenBmsThenGaugeWithoutStubVoltageNow(@TempDir Path temp)
            throws IOException {
        final Path gauge = Files.createDirectories(temp.resolve("mt6379-gauge1"));
        writeUtf8(gauge.resolve("voltage_now"), "4000000\n");
        assertEquals(DeviceTelemetry.UNKNOWN_VOLTAGE, TelemetrySources.readVoltageFromSysfs(temp.toFile()));

        writeUtf8(gauge.resolve("bat_vol_get"), "4245\n");
        assertEquals(4245L, TelemetrySources.readVoltageFromSysfs(temp.toFile()));

        final Path bms = Files.createDirectories(temp.resolve("bms"));
        writeUtf8(bms.resolve("voltage_now"), "4231000\n");
        assertEquals(4231L, TelemetrySources.readVoltageFromSysfs(temp.toFile()));

        final Path battery = Files.createDirectories(temp.resolve("battery"));
        writeUtf8(battery.resolve("voltage_now"), "4250000\n");
        assertEquals(4250L, TelemetrySources.readVoltageFromSysfs(temp.toFile()));
    }

    @Test
    void readCpuFreqsPrefersPerCoreAndFallsBackToPolicies(@TempDir Path temp) throws IOException {
        final Path policy0 = Files.createDirectories(temp.resolve("cpufreq/policy0"));
        final Path policy4 = Files.createDirectories(temp.resolve("cpufreq/policy4"));
        writeUtf8(policy0.resolve("scaling_cur_freq"), "1200000\n");
        writeUtf8(policy4.resolve("scaling_cur_freq"), "2400000\n");

        final CpuFreqReading fromPolicies = TelemetrySources.readCpuFreqs(temp.toFile());
        assertEquals(2_400_000L, fromPolicies.maxKhz());
        assertEquals(1_800_000L, fromPolicies.avgKhz());

        final Path cpu0 = Files.createDirectories(temp.resolve("cpu0/cpufreq"));
        final Path cpu1 = Files.createDirectories(temp.resolve("cpu1/cpufreq"));
        writeUtf8(cpu0.resolve("scaling_cur_freq"), "900000\n");
        writeUtf8(cpu1.resolve("scaling_cur_freq"), "1500000\n");

        final CpuFreqReading fromCores = TelemetrySources.readCpuFreqs(temp.toFile());
        assertEquals(1_500_000L, fromCores.maxKhz());
        assertEquals(1_200_000L, fromCores.avgKhz());
    }

    private static void writeUtf8(Path path, String text) throws IOException {
        Files.write(path, text.getBytes(StandardCharsets.UTF_8));
    }
}
