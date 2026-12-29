package com.gamescrcpy.server.wrappers;

import android.os.BatteryManager;
import android.os.IInterface;
import com.gamescrcpy.server.Log;
import com.gamescrcpy.server.device.DeviceStatusSampler;
import java.lang.reflect.Constructor;
import java.lang.reflect.Method;

public final class BatteryProperties implements DeviceStatusSampler.Battery {

    private static final int PROPERTY_CAPACITY = BatteryManager.BATTERY_PROPERTY_CAPACITY;
    private static final int PROPERTY_STATUS = 6;
    private static final int TEMPERATURE_TYPE_BATTERY = 2;
    private static final int BATTERY_SCALE = 100;
    private static final int UNKNOWN_TEMPERATURE = Integer.MIN_VALUE;
    private static final float MIN_CELSIUS = -50f;
    private static final float MAX_CELSIUS = 200f;

    interface Properties {
        Long read(int id) throws ReflectiveOperationException;
    }

    interface Temperature {
        Float readCelsius() throws ReflectiveOperationException;
    }

    private final Properties properties;
    private final Temperature temperature;
    private boolean propertiesWarned;
    private boolean temperatureWarned;

    BatteryProperties(Properties properties, Temperature temperature) {
        this.properties = properties;
        this.temperature = temperature;
    }

    public static BatteryProperties create() throws PlatformException {
        PlatformException failure = null;
        Properties properties = null;
        Temperature temperature = null;
        try {
            properties = propertyService();
        } catch (PlatformException e) {
            failure = e;
        }
        try {
            temperature = temperatureService();
        } catch (PlatformException e) {
            if (failure == null) {
                failure = e;
            } else {
                failure.addSuppressed(e);
            }
        }
        if (properties == null && temperature == null) {
            throw new PlatformException("neither the battery properties nor the thermal service can be read", failure);
        }
        return new BatteryProperties(properties, temperature);
    }

    @Override
    public synchronized DeviceStatusSampler.BatteryReading read() {
        final int level = readLevel();
        final int status = level >= 0 ? readStatus() : BatteryManager.BATTERY_STATUS_UNKNOWN;
        final int tempDeciC = readTemperatureDeciC();
        if (level < 0 && tempDeciC == UNKNOWN_TEMPERATURE) {
            return null;
        }
        return new DeviceStatusSampler.BatteryReading(true, level, BATTERY_SCALE, status, 0, tempDeciC);
    }

    static int deciCelsius(Float celsius) {
        if (celsius == null) {
            return UNKNOWN_TEMPERATURE;
        }
        final float value = celsius.floatValue();
        if (!Float.isFinite(value) || value <= MIN_CELSIUS || value >= MAX_CELSIUS) {
            return UNKNOWN_TEMPERATURE;
        }
        return Math.round(value * 10f);
    }

    private int readLevel() {
        if (properties == null) {
            return -1;
        }
        try {
            final Long value = properties.read(PROPERTY_CAPACITY);
            if (value == null || value.longValue() < 0 || value.longValue() > BATTERY_SCALE) {
                return -1;
            }
            return value.intValue();
        } catch (ReflectiveOperationException | RuntimeException e) {
            warnProperties("the battery level cannot be read from batteryproperties", e);
            return -1;
        }
    }

    private int readStatus() {
        try {
            final Long value = properties.read(PROPERTY_STATUS);
            if (value == null || value.longValue() < BatteryManager.BATTERY_STATUS_UNKNOWN
                    || value.longValue() > BatteryManager.BATTERY_STATUS_FULL) {
                return BatteryManager.BATTERY_STATUS_UNKNOWN;
            }
            return value.intValue();
        } catch (ReflectiveOperationException | RuntimeException e) {
            warnProperties("the battery status cannot be read from batteryproperties", e);
            return BatteryManager.BATTERY_STATUS_UNKNOWN;
        }
    }

    private int readTemperatureDeciC() {
        if (temperature == null) {
            return UNKNOWN_TEMPERATURE;
        }
        try {
            return deciCelsius(temperature.readCelsius());
        } catch (ReflectiveOperationException | RuntimeException e) {
            warnTemperature("the battery temperature cannot be read from thermalservice", e);
            return UNKNOWN_TEMPERATURE;
        }
    }

    private void warnProperties(String message, Exception cause) {
        if (propertiesWarned) {
            return;
        }
        propertiesWarned = true;
        Log.w(message, cause);
    }

    private void warnTemperature(String message, Exception cause) {
        if (temperatureWarned) {
            return;
        }
        temperatureWarned = true;
        Log.w(message, cause);
    }

    private static Properties propertyService() throws PlatformException {
        final IInterface service = SystemServices.get("batteryproperties", "android.os.IBatteryPropertiesRegistrar");
        try {
            final Class<?> propertyClass = Class.forName("android.os.BatteryProperty");
            final Constructor<?> constructor = propertyClass.getDeclaredConstructor();
            final Method getProperty = service.getClass().getMethod("getProperty", int.class, propertyClass);
            final Method getLong = propertyClass.getMethod("getLong");
            return id -> {
                final Object property = constructor.newInstance();
                final int result = (Integer) getProperty.invoke(service, id, property);
                if (result != 0) {
                    return null;
                }
                return (Long) getLong.invoke(property);
            };
        } catch (ReflectiveOperationException | RuntimeException e) {
            throw new PlatformException("cannot read android.os.IBatteryPropertiesRegistrar", e);
        }
    }

    private static Temperature temperatureService() throws PlatformException {
        final IInterface service = SystemServices.get("thermalservice", "android.os.IThermalService");
        try {
            final Class<?> tempClass = Class.forName("android.os.Temperature");
            final Method getType = tempClass.getMethod("getType");
            final Method getValue = tempClass.getMethod("getValue");
            Method byType = null;
            try {
                byType = service.getClass().getMethod("getCurrentTemperaturesWithType", int.class);
            } catch (NoSuchMethodException ignored) {
            }
            if (byType != null) {
                final Method lookup = byType;
                return () -> firstBatteryTemperature(lookup.invoke(service, TEMPERATURE_TYPE_BATTERY), getType,
                        getValue);
            }
            final Method all = service.getClass().getMethod("getCurrentTemperatures");
            return () -> firstBatteryTemperature(all.invoke(service), getType, getValue);
        } catch (ReflectiveOperationException | RuntimeException e) {
            throw new PlatformException("cannot read android.os.IThermalService", e);
        }
    }

    private static Float firstBatteryTemperature(Object array, Method getType, Method getValue)
            throws ReflectiveOperationException {
        if (!(array instanceof Object[] items)) {
            return null;
        }
        for (Object item : items) {
            if (item == null) {
                continue;
            }
            final Object type = getType.invoke(item);
            if (type instanceof Integer id && id.intValue() == TEMPERATURE_TYPE_BATTERY) {
                final Object value = getValue.invoke(item);
                return value instanceof Float number ? number : null;
            }
        }
        return null;
    }
}
