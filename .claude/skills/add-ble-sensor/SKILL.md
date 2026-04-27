---
name: add-ble-sensor
description: "
  Scaffold all boilerplate for a new BLE sensor type: BLEAbstractDevice subclass, BLEAbstractSensor
  subclass, SensorData implementation, DeviceType enum entry, GattAttributes UUID registration,
  and DevicesHelper.createDevice() factory wiring. Use when adding a new Bluetooth LE sensor,
  supporting a new BLE peripheral type, or implementing a new wearable data source. Trigger
  phrases: "add BLE sensor", "new BLE device", "Bluetooth sensor", "add wearable sensor".
  Do NOT use for ANT+ sensors (they extend AntAbstractDevice, not BLEAbstractDevice).
---

## Before You Start

Read these files:
- `OsmAnd/src/net/osmand/plus/plugins/externalsensors/devices/ble/BLEAbstractDevice.java` — base class
- `OsmAnd/src/net/osmand/plus/plugins/externalsensors/sensors/ble/BLEBikeSensor.java` — BLE sensor example
- `OsmAnd/src/net/osmand/plus/plugins/externalsensors/GattAttributes.java` — UUID registry
- `OsmAnd/src/net/osmand/plus/plugins/externalsensors/DevicesHelper.java` — `createDevice()` and scan filter
- `OsmAnd/src/net/osmand/plus/plugins/externalsensors/devices/DeviceType.java` — DeviceType enum

## Steps

### 1. Register the BLE service UUID

Open `GattAttributes.java` and add your service UUID constant:

```java
public static final String MY_SENSOR_SERVICE = "0000XXXX-0000-1000-8000-00805f9b34fb";
public static final String MY_SENSOR_CHARACTERISTIC = "0000YYYY-0000-1000-8000-00805f9b34fb";
```

### 2. Create the SensorData class

Create `OsmAnd/src/net/osmand/plus/plugins/externalsensors/sensors/ble/BLEMySensorData.java`:

```java
public class BLEMySensorData implements SensorData {
    private final long timestamp;
    private final float myValue; // e.g., heart rate, temperature

    public BLEMySensorData(long timestamp, float myValue) {
        this.timestamp = timestamp;
        this.myValue = myValue;
    }

    @Override
    public List<SensorDataField> getDataFields() {
        return Collections.singletonList(
            new SensorDataField(R.string.my_sensor_label, -1, myValue));
    }

    @Override
    public List<SensorWidgetDataField> getWidgetFields() {
        return Collections.singletonList(new SensorWidgetDataField(
            SensorWidgetDataFieldType.MY_FIELD_TYPE, R.string.my_sensor_label, -1, myValue));
    }

    public float getMyValue() { return myValue; }
}
```

### 3. Create the BLE Sensor class

Create `OsmAnd/src/net/osmand/plus/plugins/externalsensors/sensors/ble/BLEMySensor.java`:

```java
public class BLEMySensor extends BLEAbstractSensor {
    @Nullable private BLEMySensorData lastData;

    public BLEMySensor(@NonNull AbstractDevice device) {
        super(device, GattAttributes.MY_SENSOR_CHARACTERISTIC);
    }

    @NonNull @Override public String getName() { return "My BLE Sensor"; }

    @Override
    public void onCharacteristicRead(@NonNull BluetoothGatt gatt,
            @NonNull BluetoothGattCharacteristic characteristic, int status) {
        if (status == BluetoothGatt.GATT_SUCCESS) parseData(characteristic.getValue());
    }

    @Override
    public void onCharacteristicChanged(@NonNull BluetoothGatt gatt,
            @NonNull BluetoothGattCharacteristic characteristic) {
        parseData(characteristic.getValue());
    }

    private void parseData(byte[] data) {
        if (data == null || data.length < 2) return;
        // Parse per BLE spec for this service
        float value = (data[1] & 0xFF); // example: single byte
        lastData = new BLEMySensorData(System.currentTimeMillis(), value);
        fireSensorDataEvent(lastData);
        // CRITICAL: staleness timer resets only when value CHANGES.
        // A constant reading (e.g., steady HR=60) makes the widget go blank after 10s.
    }

    @Nullable @Override
    public SensorData getLastSensorData() { return lastData; }
}
```

### 4. Create the BLE Device class

Create `OsmAnd/src/net/osmand/plus/plugins/externalsensors/devices/ble/BLEMyDevice.java`:

```java
public class BLEMyDevice extends BLEAbstractDevice {
    public BLEMyDevice(@NonNull BluetoothDevice device, @NonNull String deviceId) {
        super(device, deviceId);
    }

    @NonNull @Override
    public DeviceType getDeviceType() { return DeviceType.BLE_MY_SENSOR; }

    @Override
    protected void registerSensors() {
        addSensor(new BLEMySensor(this));
    }

    @Override
    public List<UUID> getServiceUUIDs() {
        return Collections.singletonList(UUID.fromString(GattAttributes.MY_SENSOR_SERVICE));
    }
}
```

### 5. Add DeviceType enum entry

Open `DeviceType.java` and add:

```java
BLE_MY_SENSOR("ble_my_sensor", R.string.my_sensor_name, R.drawable.ic_my_sensor, true),
//           (id string,       name resource,              icon,                    isBle)
```

### 6. Wire in DevicesHelper

Open `DevicesHelper.java`:

```java
// In createDevice():
case BLE_MY_SENSOR:
    return new BLEMyDevice(bluetoothDevice, deviceId);

// In getServiceUUIDs() — adds to BLE scan filter so devices appear in scan:
serviceUUIDs.add(UUID.fromString(GattAttributes.MY_SENSOR_SERVICE));
```

**Note**: The current BLE scan filter only covers 4 service UUIDs (HR, CSC, RSC, Health Therm). If you omit `getServiceUUIDs()`, the device won't appear in scan results.

## Common Mistakes

1. **BLE GATT queue timeout**: The BLE command queue has no timeout. A hung read blocks all further sensor data until reconnect. Consider adding a watchdog timer in production code.

2. **Staleness with constant value**: `fireSensorDataEvent()` resets the staleness timer, but the widget goes blank if the VALUE doesn't change for 10+ seconds. For sensors with naturally constant readings, fire a heartbeat event periodically.

3. **Missing scan UUID**: Omitting the service UUID from `DevicesHelper.getServiceUUIDs()` means `connectAfterScan()` never finds the device — connection silently fails.

4. **Copy-on-write listener allocation**: The listener list uses copy-on-write. Adding/removing listeners on onResume/onPause creates a new ArrayList each time — tolerable but avoid rapid add/remove cycles.

## Verify

```bash
./gradlew :OsmAnd:compileDebugKotlin
```

On device: open Plugins → External Sensors → Add sensor. The new sensor type should appear in the BLE scan results when a matching peripheral is nearby.
