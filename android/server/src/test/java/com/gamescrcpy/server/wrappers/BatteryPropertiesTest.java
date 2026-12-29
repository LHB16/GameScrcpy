package com.gamescrcpy.server.wrappers;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import android.os.BatteryManager;
import com.gamescrcpy.server.device.DeviceStatusSampler;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;

class BatteryPropertiesTest {

    private static final int PROPERTY_STATUS = 6;
    private static final int UNKNOWN_TEMPERATURE = Integer.MIN_VALUE;

    @Test
    void readsLevelStatusAndTemperatureFromSystemServices() {
        final BatteryProperties battery = new BatteryProperties(
                id -> id == BatteryManager.BATTERY_PROPERTY_CAPACITY ? 53L
                        : id == PROPERTY_STATUS ? 2L : null,
                () -> 32.4f);
        final DeviceStatusSampler.BatteryReading reading = battery.read();
        assertNotNull(reading);
        assertTrue(reading.present());
        assertEquals(53, reading.level());
        assertEquals(100, reading.scale());
        assertEquals(2, reading.status());
        assertEquals(0, reading.plugged());
        assertEquals(324, reading.temperature());
    }

    @Test
    void returnsTemperatureAloneWhenBatteryPropertiesFail() {
        final BatteryProperties battery = new BatteryProperties(
                id -> {
                    throw new SecurityException("denied");
                },
                () -> 31.6f);
        final DeviceStatusSampler.BatteryReading reading = battery.read();
        assertNotNull(reading);
        assertEquals(-1, reading.level());
        assertEquals(316, reading.temperature());
    }

    @Test
    void returnsLevelAloneWhenThermalServiceFailsOrIsOutOfRange() {
        final BatteryProperties battery = new BatteryProperties(
                id -> id == BatteryManager.BATTERY_PROPERTY_CAPACITY ? 88L : null,
                () -> {
                    throw new IllegalStateException("unavailable");
                });
        final DeviceStatusSampler.BatteryReading reading = battery.read();
        assertNotNull(reading);
        assertEquals(88, reading.level());
        assertEquals(UNKNOWN_TEMPERATURE, reading.temperature());

        assertEquals(UNKNOWN_TEMPERATURE, BatteryProperties.deciCelsius(null));
        assertEquals(UNKNOWN_TEMPERATURE, BatteryProperties.deciCelsius(Float.NaN));
        assertEquals(UNKNOWN_TEMPERATURE, BatteryProperties.deciCelsius(Float.POSITIVE_INFINITY));
        assertEquals(UNKNOWN_TEMPERATURE, BatteryProperties.deciCelsius(-60f));
        assertEquals(UNKNOWN_TEMPERATURE, BatteryProperties.deciCelsius(250f));
        assertEquals(325, BatteryProperties.deciCelsius(32.46f));
    }

    @Test
    void returnsNullWhenNeitherServiceYieldsAUsableReading() {
        final BatteryProperties outOfRange = new BatteryProperties(
                id -> 105L,
                () -> Float.NaN);
        assertNull(outOfRange.read());

        final BatteryProperties empty = new BatteryProperties(null, null);
        assertNull(empty.read());
    }

    @Test
    void broadcastUsesFallbackOnlyWhenStickyIsNullAndCachesIt() {
        final AtomicInteger stickyCalls = new AtomicInteger();
        final AtomicInteger fallbackCreated = new AtomicInteger();
        final DeviceStatusSampler.BatteryReading expected =
                new DeviceStatusSampler.BatteryReading(true, 53, 100, 2, 0, 324);

        final BatteryBroadcast broadcast = new BatteryBroadcast(
                () -> {
                    stickyCalls.incrementAndGet();
                    return null;
                },
                () -> {
                    fallbackCreated.incrementAndGet();
                    return () -> expected;
                });

        assertEquals(expected, broadcast.read());
        assertEquals(expected, broadcast.read());
        assertEquals(1, stickyCalls.get());
        assertEquals(1, fallbackCreated.get());
    }

    @Test
    void broadcastNeverCreatesFallbackWhenStickyWorks() {
        final AtomicInteger fallbackCreated = new AtomicInteger();
        final DeviceStatusSampler.BatteryReading expected =
                new DeviceStatusSampler.BatteryReading(true, 90, 100, 3, 0, 290);

        final BatteryBroadcast broadcast = new BatteryBroadcast(
                () -> expected,
                () -> {
                    fallbackCreated.incrementAndGet();
                    return null;
                });

        assertEquals(expected, broadcast.read());
        assertEquals(0, fallbackCreated.get());
    }
}
