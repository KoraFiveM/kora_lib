local isFiniteNumber = Kora.util.isFiniteNumber

local vehicleTypes = {
    automobile = true,
    bike = true,
    boat = true,
    heli = true,
    plane = true,
    submarine = true,
    trailer = true,
    train = true,
}

---@param model string | number
---@return number
local function resolveModel(model)
    assert(type(model) == 'string' or type(model) == 'number', KoraLang('Modules.Entities.vehicle_model_invalid'))
    return type(model) == 'string' and joaat(model) or model
end

---@param coords table
---@return number, number, number, number
local function resolveCoords(coords)
    assert(type(coords) == 'table', KoraLang('Modules.Entities.vehicle_coords_table'))
    assert(
        isFiniteNumber(coords.x) and isFiniteNumber(coords.y) and isFiniteNumber(coords.z),
        KoraLang('Modules.Entities.vehicle_coords_invalid')
    )

    local heading = coords.w or coords.heading or 0.0
    assert(isFiniteNumber(heading), KoraLang('Modules.Entities.vehicle_heading_invalid'))
    return coords.x, coords.y, coords.z, heading
end

---Creates a networked vehicle on the server for OneSync strict entity lockdown.
---Returns the network id, which can be passed to clients or stored by a garage.
---@param model string | number Vehicle model name or hash.
---@param coords table Coordinates with x, y, z, and optional w/heading.
---@param vehicleType KoraServerVehicleType? Server setter type; defaults to automobile.
---@return number | false, string?
function Kora.entities.createVehicle(model, coords, vehicleType)
    local modelHash = resolveModel(model)
    local typeName = vehicleType or 'automobile'
    assert(vehicleTypes[typeName], KoraLang('Modules.Entities.vehicle_type_invalid', tostring(typeName)))

    local x, y, z, heading = resolveCoords(coords)
    if not Kora.lookup.model(modelHash, 'vehicle') then
        return false, KoraLang('Modules.Entities.vehicle_model_missing')
    end

    local vehicle = CreateVehicleServerSetter(modelHash, typeName, x, y, z, heading)
    if vehicle == 0 or not DoesEntityExist(vehicle) then
        return false, KoraLang('Modules.Entities.vehicle_create_failed')
    end

    return NetworkGetNetworkIdFromEntity(vehicle)
end
