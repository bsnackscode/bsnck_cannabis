-- helpers/notify.lua
-- ox_lib notifications (quiet)

local bsnck = require 'helpers.utils'
local Constants = require 'helpers.constants'

local M = {}

local backendOK = (Config.Notify == 'ox_lib')

if IsDuplicityVersion() then
    -- SERVER: send a toast to one player (silent no-op on bad backend)
    ---@return boolean ok, string|nil err
    function M.to(src, msg, ntype, duration)
        if not backendOK then return false, 'notify_backend' end
        if type(src) ~= 'number' or src <= 0 then return false, 'invalid_src' end
        if type(msg) ~= 'string' or msg == '' then return false, 'invalid_message' end
        TriggerClientEvent(Constants.Events.ClientNotify, src, msg, ntype or 'inform', duration or 3000)
        return true
    end
else
    -- CLIENT: show toast via ox_lib; otherwise do nothing (no chat fallback)
    local function show(msg, ntype, duration)
        if backendOK and lib and lib.notify then
            lib.notify({
                description = tostring(msg),
                type = ntype or 'inform',
                duration = duration or 3000
            })
        elseif Config.Debug then
            -- optional: tiny debug hint; remove if you want absolute silence
            bsnck.debug('notify skipped (lib.notify unavailable)')
        end
    end

    function M.send(msg, ntype, duration)
        if type(msg) ~= 'string' or msg == '' then return end
        show(msg, ntype, duration)
    end

    RegisterNetEvent(Constants.Events.ClientNotify, function(msg, ntype, duration)
        M.send(msg, ntype, duration)
    end)
end

return M
