-- helpers/player.lua
-- Player helpers (server-first). On client, functions are safe no-ops.

local bsnck = require 'helpers.utils'
local M = {}

if IsDuplicityVersion() then
    -- ───────────────────────── SERVER ─────────────────────────
    local fw = require 'helpers.framework' -- server-only helper

    local function getPD(src)
        local p = fw.getPlayer(src)
        return p and p.PlayerData or nil, p
    end

    --- Does the player exist (framework-side)?
    ---@param src number Player source
    ---@return boolean exists
    function M.exists(src)
        local pd = getPD(src)
        return pd ~= nil
    end

    --- Get a stable identifier (citizenid if available; fallback to src string)
    ---@param src number Player source
    ---@return string identifier
    function M.id(src)
        local pd, ply = getPD(src)
        if ply then
            local id = (pd and pd.citizenid) or fw.getIdentifier(ply)
            return id or ('src:' .. tostring(src))
        end
        return ('src:' .. tostring(src))
    end

    --- Get player name (firstname lastname > name > Rockstar name)
    ---@param src number Player source
    ---@return string name
    function M.name(src)
        local pd = select(1, getPD(src))
        if pd then
            local ci = pd.charinfo or pd.charInfo
            if ci and ci.firstname and ci.lastname then
                return tostring(ci.firstname) .. ' ' .. tostring(ci.lastname)
            end
            if pd.name then return tostring(pd.name) end
        end
        return GetPlayerName(src) or ('Player ' .. tostring(src))
    end

    --- Get job info: { name, label, grade = { name, level }, onDuty = boolean }
    ---@param src number Player source
    ---@return table|nil job
    function M.job(src)
        local pd = select(1, getPD(src))
        if not pd or not pd.job then return nil end
        local j = pd.job
        local grade = j.grade or {}
        local level = grade.level or grade.grade or grade -- tolerate variants
        local onDuty = (j.onduty ~= nil) and j.onduty or (j.onDuty ~= nil and j.onDuty) or false
        return {
            name   = j.name or 'unemployed',
            label  = j.label or j.name or 'Unemployed',
            grade  = {
                name  = grade.name or tostring(level or 0),
                level = tonumber(level) or 0,
            },
            onDuty = onDuty
        }
    end

    --- Get gang info (Qbox/QBCore): { name, label, grade = { name, level } }
    ---@param src number Player source
    ---@return table|nil gang
    function M.gang(src)
        local pd = select(1, getPD(src))
        if not pd or not pd.gang then return nil end
        local g = pd.gang
        local grade = g.grade or {}
        local level = grade.level or grade.grade or grade
        return {
            name  = g.name or 'none',
            label = g.label or g.name or 'None',
            grade = {
                name  = grade.name or tostring(level or 0),
                level = tonumber(level) or 0,
            }
        }
    end

    --- Get player money from specific account
    ---@param src number Player source
    ---@param account string Account type ('cash', 'bank', etc.)
    ---@return number amount
    function M.getMoney(src, account)
        local pd = select(1, getPD(src))
        if not pd or not pd.money then return 0 end
        account = account or 'cash'
        return tonumber(pd.money[account]) or 0
    end

    --- Add money to player account
    ---@param src number Player source
    ---@param account string Account type
    ---@param amount number Amount to add
    ---@return boolean success
    function M.addMoney(src, account, amount)
        local ply = fw.getPlayer(src)
        if not ply or not ply.Functions or not ply.Functions.AddMoney then return false end
        account = account or 'cash'
        amount = tonumber(amount) or 0
        if amount <= 0 then return false end
        ply.Functions.AddMoney(account, amount)
        return true
    end

    --- Remove money from player account
    ---@param src number Player source
    ---@param account string Account type
    ---@param amount number Amount to remove
    ---@return boolean success
    function M.removeMoney(src, account, amount)
        local ply = fw.getPlayer(src)
        if not ply or not ply.Functions or not ply.Functions.RemoveMoney then return false end
        account = account or 'cash'
        amount = tonumber(amount) or 0
        if amount <= 0 then return false end
        ply.Functions.RemoveMoney(account, amount)
        return true
    end

    --- Check if player can perform action on entity (ownership + bypass jobs)
    ---@param src number Player source
    ---@param ownerCitizenid string The citizenid of the entity owner
    ---@param bypassJobs table|nil List of jobs that can bypass ownership (default: Config.Weed.ownership.bypassJobs)
    ---@return boolean canPerformAction
    ---@return string|nil errorReason ('not_owner' or 'no_bypass')
    function M.canPerformAction(src, ownerCitizenid, bypassJobs)
        local citizenid = M.id(src)

        -- Check if player is the owner
        if citizenid == ownerCitizenid then
            return true
        end

        -- Check if player has bypass job
        bypassJobs = bypassJobs or (Config.Weed and Config.Weed.ownership and Config.Weed.ownership.bypassJobs) or {}

        if #bypassJobs > 0 then
            local playerJob = M.job(src)
            if playerJob then
                for _, jobName in ipairs(bypassJobs) do
                    if playerJob.name == jobName then
                        return true, 'bypass_job'
                    end
                end
            end
        end

        return false, 'not_owner'
    end
else
    -- ───────────────────────── CLIENT (no-ops) ─────────────────────────
    local function noopWarn(fn)
        if Config.Debug then bsnck.debug(('player.%s called on client; returning no-op'):format(fn)) end
    end

    function M.exists(_)
        noopWarn('exists')
        return false
    end

    function M.id(src)
        noopWarn('id')
        return 'src:' .. tostring(src)
    end

    function M.name(src)
        noopWarn('name')
        return GetPlayerName(src) or ('Player ' .. tostring(src))
    end

    function M.job(_)
        noopWarn('job')
        return nil
    end

    function M.gang(_)
        noopWarn('gang')
        return nil
    end

    function M.getMoney(_, _)
        noopWarn('getMoney')
        return 0
    end

    function M.addMoney(_, _, _)
        noopWarn('addMoney')
        return false
    end

    function M.removeMoney(_, _, _)
        noopWarn('removeMoney')
        return false
    end
end

return M
