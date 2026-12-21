function Kora.bridge.getFuel(vehicle)
    return exports['cdn-fuel']:GetFuel(vehicle)
end

function Kora.bridge.setFuel(vehicle, level)
    return exports['cdn-fuel']:SetFuel(vehicle, level)
end

function Kora.bridge.isElectricVehicle(vehicle)
    return false
end

exports('bridge_getFuel', Kora.bridge.getFuel)
exports('bridge_setFuel', Kora.bridge.setFuel)
exports('bridge_isElectricVehicle', Kora.bridge.isElectricVehicle)
