-- server.lua

local allowedExtensions = {
    ["lua"] = true, ["xml"] = true, ["html"] = true, ["map"] = true,
    ["js"] = true, ["css"] = true, ["txt"] = true, ["json"] = true, ["fx"] = true, ["hlsl"] = true,
    ["png"] = true, ["jpg"] = true, ["jpeg"] = true, ["tga"] = true, ["dds"] = true,
    ["dff"] = true, ["txd"] = true, ["col"] = true, ["ifp"] = true, ["wav"] = true, ["mp3"] = true
}

local CURRENT_VERSION = "3.1"
local CURRENT_VERSION_NUM = 3.1
local GITHUB_RAW_URL = "https://raw.githubusercontent.com/ZUNII/DynamicResourceEditor/main/"

local FILES_TO_UPDATE = {
    "server.lua", "client.lua", "meta.xml", "web/editor.html", 
    "web/codemirror.min.css", "web/material-darker.min.css", "web/codemirror.min.js", "web/lua.min.js",
    "web/dialog.css", "web/dialog.js", "web/searchcursor.js", "web/search.js",
    "web/clike.js", "web/xml.js"
}

-- ==========================================
-- DATABASE (LOGS & USER PREFERENCES)
-- ==========================================
local db = dbConnect("sqlite", "logs.db")
dbExec(db, "CREATE TABLE IF NOT EXISTS activity_logs (id INTEGER PRIMARY KEY AUTOINCREMENT, time TEXT, admin TEXT, action TEXT, details TEXT, extra TEXT)")
dbExec(db, "CREATE TABLE IF NOT EXISTS user_preferences (account TEXT PRIMARY KEY, settings TEXT)")

local function addLog(player, action, details, extra)
    local t = getRealTime()
    local timeStr = string.format("%04d-%02d-%02d %02d:%02d:%02d", t.year+1900, t.month+1, t.monthday, t.hour, t.minute, t.second)
    local adminName = isElement(player) and (getPlayerName(player) .. " (" .. getAccountName(getPlayerAccount(player)) .. ")") or "Console"
    dbExec(db, "INSERT INTO activity_logs (time, admin, action, details, extra) VALUES (?, ?, ?, ?, ?)", timeStr, adminName, action, details, extra or "")
end

local function sendError(client, msg)
    outputChatBox("DRE [Error]: " .. msg, client, 255, 50, 50)
    triggerClientEvent(client, "editor:actionComplete", client)
end

local function isPlayerAdmin(player)
    if not isElement(player) then return false end
    local account = getPlayerAccount(player)
    if not account or isGuestAccount(account) then return false end
    return isObjectInACLGroup("user." .. getAccountName(account), aclGetGroup("Admin"))
end

local function isExtensionAllowed(fileName)
    local ext = fileName:match("%.([^%.]+)$") or ""
    return allowedExtensions[string.lower(ext)] or false
end

local function isResourceZipped(resName)
    local metaPath = ":" .. resName .. "/meta.xml"
    if not fileExists(metaPath) then return false end
    local testFile = fileOpen(metaPath, false)
    if not testFile then return true end
    fileClose(testFile)
    return false
end

local function detectResourceTags(resName, resElement)
    local isMap = (getResourceInfo(resElement, "type") == "map")
    local isScript = false
    local isShader = false
    local files = {}

    local meta = xmlLoadFile(":" .. resName .. "/meta.xml")
    if meta then
        table.insert(files, "meta.xml")
        for _, node in ipairs(xmlNodeGetChildren(meta)) do
            local name = xmlNodeGetName(node)
            local rawSrc = xmlNodeGetAttribute(node, "src")
            if rawSrc and isExtensionAllowed(rawSrc) then table.insert(files, rawSrc) end
            local src = (rawSrc or ""):lower()

            if name == "map" or src:match("%.map$") then isMap = true end
            if name == "script" or src:match("%.lua$") then isScript = true end
            if src:match("%.fx$") or src:match("%.hlsl$") then isShader = true end
        end
        xmlUnloadFile(meta)
    end

    if not isMap and not isShader then
        isScript = true
    end

    return {
        isMap = isMap,
        isScript = isScript and not isMap,
        isShader = isShader,
        files = files
    }
end

local tagsCache = {}

local function sendResourceList(clientRef)
    if not isElement(clientRef) then return end
    local isAdmin = isPlayerAdmin(clientRef)
    local accessLevel = isAdmin and "editor" or "readonly"

    local resList = {}
    for _, res in ipairs(getResources()) do
        local name = getResourceName(res)
        -- shortcut: cache is only cleared by DRE actions, files edited outside DRE keep old tags until DRE restarts
        local tags = tagsCache[name] or detectResourceTags(name, res)
        tagsCache[name] = tags
        table.insert(resList, { 
            name = name, 
            isMap = tags.isMap, 
            isScript = tags.isScript, 
            isShader = tags.isShader,
            running = getResourceState(res) == "running"
        })
    end
    table.sort(resList, function(a, b) return a.name < b.name end)
    triggerClientEvent(clientRef, "editor:receiveResources", clientRef, resList, isAdmin, accessLevel, CURRENT_VERSION)
end

-- ==========================================
-- USER PREFERENCES & RECENTS
-- ==========================================
addEvent("editor:savePreferences", true)
addEventHandler("editor:savePreferences", root, function(settingsJSON)
    local clientRef = client
    local account = getPlayerAccount(clientRef)
    if not account or isGuestAccount(account) then return end
    local accName = getAccountName(account)
    dbExec(db, "INSERT OR REPLACE INTO user_preferences (account, settings) VALUES (?, ?)", accName, settingsJSON)
end)

addEvent("editor:requestPreferences", true)
addEventHandler("editor:requestPreferences", root, function()
    local clientRef = client
    local account = getPlayerAccount(clientRef)
    if not account or isGuestAccount(account) then 
        return triggerClientEvent(clientRef, "editor:receivePreferences", clientRef, nil)
    end
    local accName = getAccountName(account)
    dbQuery(function(qh, ply)
        local res = dbPoll(qh, 0)
        if res and #res > 0 then
            triggerClientEvent(ply, "editor:receivePreferences", ply, res[1].settings)
        else
            triggerClientEvent(ply, "editor:receivePreferences", ply, nil)
        end
    end, {clientRef}, db, "SELECT settings FROM user_preferences WHERE account = ?", accName)
end)

addEvent("editor:requestRecentTargets", true)
addEventHandler("editor:requestRecentTargets", root, function()
    local clientRef = client
    dbQuery(function(qh, ply)
        local res = dbPoll(qh, 0) or {}
        local unique = {}
        local out = {}
        for _, row in ipairs(res) do
            local details = tostring(row.details or "")
            local resName = nil
            
            local toRes = details:match("to%s+([%w_%-]+)")
            if toRes then
                resName = toRes
            else
                resName = details:match("^([%w_%-]+)/") or details:match("^([%w_%-]+)")
            end

            if resName and resName ~= "" and getResourceFromName(resName) and not unique[resName] then
                unique[resName] = true
                table.insert(out, resName)
                if #out >= 5 then break end
            end
        end
        triggerClientEvent(ply, "editor:receiveRecentTargets", ply, out)
    end, {clientRef}, db, "SELECT details FROM activity_logs WHERE action IN ('SAVE', 'CREATE', 'RENAME', 'COPY', 'MULTI-COPY') ORDER BY id DESC LIMIT 100")
end)

addEventHandler("onPlayerLogin", root, function()
    sendResourceList(source)
    triggerClientEvent(source, "editor:reloadPreferences", source)
end)

addEventHandler("onPlayerLogout", root, function()
    sendResourceList(source)
    triggerClientEvent(source, "editor:reloadPreferences", source)
end)

local function updateMeta(resName, action, fileName, oldFileName)
    local metaPath = ":" .. resName .. "/meta.xml"
    local meta = xmlLoadFile(metaPath)
    if not meta then return false end

    local changed = false
    if action == "add" then
        local exists = false
        for _, node in ipairs(xmlNodeGetChildren(meta)) do
            if xmlNodeGetAttribute(node, "src") == fileName then exists = true break end
        end
        if not exists then
            local nodeType = "file"
            if fileName:match("%.lua$") then nodeType = "script"
            elseif fileName:match("%.map$") then nodeType = "map" end
            local newNode = xmlCreateChild(meta, nodeType)
            xmlNodeSetAttribute(newNode, "src", fileName)
            if nodeType == "script" then xmlNodeSetAttribute(newNode, "type", "client") end
            changed = true
        end
    elseif action == "remove" then
        for _, node in ipairs(xmlNodeGetChildren(meta)) do
            if xmlNodeGetAttribute(node, "src") == fileName then
                xmlDestroyNode(node)
                changed = true
                break
            end
        end
    elseif action == "rename" then
        for _, node in ipairs(xmlNodeGetChildren(meta)) do
            if xmlNodeGetAttribute(node, "src") == oldFileName then
                xmlNodeSetAttribute(node, "src", fileName)
                changed = true
                break
            end
        end
    end
    if changed then xmlSaveFile(meta) end
    xmlUnloadFile(meta)
end

-- Refresh only the touched resource instead of scanning every resource on the server
local function refreshResource(resName)
    tagsCache[resName] = nil
    refreshResources(false, getResourceFromName(resName) or nil)
end

local function finishAction(client, targetRes, msg)
    refreshResource(targetRes)
    if msg then outputChatBox(msg, client, 0, 255, 0) end
    triggerClientEvent(client, "editor:actionComplete", client)
    triggerClientEvent(client, "editor:syncDirectory", client, targetRes)
end

local function readFileContent(path)
    local file = fileOpen(path, true)
    if not file then return nil end
    local size = fileGetSize(file)
    local content = size > 0 and fileRead(file, size) or ""
    fileClose(file)
    return content
end

local MAX_BACKUPS_PER_FILE = 20

-- Keep only the newest backups of one file; older backup files are deleted and dropped from the backup list
local function pruneBackups(resName, fileName)
    dbQuery(function(qh)
        local rows = dbPoll(qh, 0) or {}
        for _, row in ipairs(rows) do
            if row.extra ~= "" and fileExists(row.extra) then fileDelete(row.extra) end
            dbExec(db, "UPDATE activity_logs SET extra = '' WHERE id = ?", row.id)
        end
    end, db, "SELECT id, extra FROM activity_logs WHERE action IN ('SAVE', 'DELETE') AND details = ? AND extra != '' ORDER BY id DESC LIMIT -1 OFFSET ?", resName .. "/" .. fileName, MAX_BACKUPS_PER_FILE)
end

local function createBackup(resName, fileName)
    local path = ":" .. resName .. "/" .. fileName
    if fileExists(path) then
        local content = readFileContent(path)
        if not content then return nil end

        local t = getRealTime()
        local ts = string.format("%04d_%02d_%02d_%02d%02d%02d", t.year+1900, t.month+1, t.monthday, t.hour, t.minute, t.second)
        local safeFileName = fileName:gsub("[\\/]", "_")
        local backupPath = "backups/" .. resName .. "/" .. safeFileName .. "_" .. ts .. ".backup"
        
        local bFile = fileCreate(backupPath)
        if bFile then
            fileWrite(bFile, content)
            fileClose(bFile)
            return backupPath
        end
    end
    return nil
end

-- ==========================================
-- GITHUB AUTO-UPDATER
-- ==========================================
local function downloadFile(index, newVersion, player)
    if index > #FILES_TO_UPDATE then
        outputChatBox("[Updater] All files downloaded successfully! Restarting...", player or root, 0, 255, 0)
        restartResource(getThisResource())
        return
    end
    local fileName = FILES_TO_UPDATE[index]
    fetchRemote(GITHUB_RAW_URL .. fileName, function(responseData, errorNo)
        if errorNo == 0 then
            if fileExists(fileName) then fileDelete(fileName) end
            local file = fileCreate(fileName)
            if file then
                fileWrite(file, responseData)
                fileClose(file)
                if isElement(player) then
                    triggerClientEvent(player, "editor:onEditorStatus", player, string.format("Updating (%d/%d): %s", index, #FILES_TO_UPDATE, fileName), "#2196F3")
                end
                outputChatBox("[Updater] Downloaded: " .. fileName, player or root, 200, 200, 200)
                return downloadFile(index + 1, newVersion, player)
            end
        end
        -- shortcut: files already written stay replaced, a failed update can leave a mixed install until it is re-run
        outputChatBox("[Updater] Failed to download " .. fileName .. " (error " .. tostring(errorNo) .. "). Update aborted.", player or root, 255, 50, 50)
        if isElement(player) then triggerClientEvent(player, "editor:actionComplete", player) end
    end)
end

local function checkForUpdates(player)
    if not isPlayerAdmin(player) then 
        return sendError(player, "Permission Denied: Only ACL Admins can use the updater.") 
    end
    outputChatBox("[Updater] Checking GitHub repository for new releases...", player, 200, 200, 255)
    fetchRemote(GITHUB_RAW_URL .. "version.txt", function(responseData, errorNo)
        if errorNo == 0 then
            local remoteVersion = tonumber(responseData)
            if remoteVersion and remoteVersion > CURRENT_VERSION_NUM then
                outputChatBox(string.format("[Updater] New version detected (v%.1f). Starting update...", remoteVersion), player, 0, 255, 0)
                downloadFile(1, remoteVersion, player)
            else
                outputChatBox(string.format("[Updater] DRE is already up to date (Current version: v%s).", CURRENT_VERSION), player, 0, 255, 255)
                triggerClientEvent(player, "editor:onEditorStatus", player, string.format("DRE is up to date (v%s)", CURRENT_VERSION), "#4CAF50")
                triggerClientEvent(player, "editor:actionComplete", player)
            end
        else
            sendError(player, "Failed to connect to GitHub update server (Error code: " .. tostring(errorNo) .. ").")
        end
    end)
end

addCommandHandler("updateeditor", function(player) checkForUpdates(player) end)
addEvent("editor:checkUpdate", true)
addEventHandler("editor:checkUpdate", root, function() checkForUpdates(client) end)

-- ==========================================
-- FILE & RESOURCE EVENTS
-- ==========================================
addEvent("editor:requestResources", true)
addEventHandler("editor:requestResources", root, function()
    sendResourceList(client)
end)

-- Every editable file of every resource as "resource/file", for the quick open dialog
addEvent("editor:requestAllFiles", true)
addEventHandler("editor:requestAllFiles", root, function()
    local out = {}
    for _, res in ipairs(getResources()) do
        local name = getResourceName(res)
        local tags = tagsCache[name] or detectResourceTags(name, res)
        tagsCache[name] = tags
        for _, f in ipairs(tags.files) do table.insert(out, name .. "/" .. f) end
    end
    triggerClientEvent(client, "editor:receiveAllFiles", client, out)
end)

addEvent("editor:resourceAction", true)
addEventHandler("editor:resourceAction", root, function(resName, action)
    local clientRef = client
    if not isPlayerAdmin(clientRef) then
        return sendError(clientRef, "Read-Only: You need to be an ACL Admin to start/stop resources!")
    end
    local res = getResourceFromName(resName)
    if not res then return sendError(clientRef, "Resource not found: " .. tostring(resName)) end
    local ok
    if action == "start" then ok = startResource(res, true)
    elseif action == "stop" then ok = stopResource(res)
    elseif action == "restart" then ok = restartResource(res)
    else return sendError(clientRef, "Unknown action.") end
    if not ok then return sendError(clientRef, "Could not " .. action .. " " .. resName .. " (check debugscript / ACL).") end
    addLog(clientRef, action:upper(), resName)
    outputChatBox("DRE: " .. action .. " " .. resName, clientRef, 0, 255, 0)
    triggerClientEvent(clientRef, "editor:actionComplete", clientRef)
    -- start/stop finish on a later frame, so report the new state shortly after
    setTimer(sendResourceList, 500, 1, clientRef)
end)

addEvent("editor:requestFiles", true)
addEventHandler("editor:requestFiles", root, function(resName)
    local clientRef = client
    local fileList = {}
    local meta = xmlLoadFile(":" .. resName .. "/meta.xml")
    if meta then
        table.insert(fileList, "meta.xml")
        for _, node in ipairs(xmlNodeGetChildren(meta)) do
            local src = xmlNodeGetAttribute(node, "src")
            if src and isExtensionAllowed(src) then 
                table.insert(fileList, src) 
            end
        end
        xmlUnloadFile(meta)
    end
    triggerClientEvent(clientRef, "editor:receiveFiles", clientRef, fileList)
end)

addEvent("editor:requestContent", true)
addEventHandler("editor:requestContent", root, function(resName, fileName)
    local clientRef = client
    if not isExtensionAllowed(fileName) then
        return sendError(clientRef, "Filetype not supported!")
    end
    local path = ":" .. resName .. "/" .. fileName
    if fileExists(path) then
        local file = fileOpen(path, true)
        local size = fileGetSize(file)
        if size > 2097152 then 
            fileClose(file) 
            return sendError(clientRef, "File too big (> 2MB)!") 
        end
        local content = (size > 0) and fileRead(file, size) or ""
        fileClose(file)
        triggerClientEvent(clientRef, "editor:receiveContent", clientRef, content, resName, fileName, md5(content))
    else
        sendError(clientRef, "File not found.")
    end
end)

addEvent("editor:saveFile", true)
addEventHandler("editor:saveFile", root, function(resName, fileName, content, autoRestart, baseHash, force)
    local clientRef = client
    if not isPlayerAdmin(clientRef) then
        return sendError(clientRef, "Read-Only: You need to be an ACL Admin to save files!")
    end
    if not isExtensionAllowed(fileName) then
        return sendError(clientRef, "Filetype not supported!")
    end
    if isResourceZipped(resName) then
        return sendError(clientRef, "Resource is zipped! Unzip it on the server to save files.")
    end
    local path = ":" .. resName .. "/" .. fileName
    -- someone else changed the file since this client loaded it: ask before overwriting
    if not force and type(baseHash) == "string" and baseHash ~= "" and fileExists(path) then
        local current = readFileContent(path)
        if current and md5(current) ~= baseHash then
            triggerClientEvent(clientRef, "editor:saveConflict", clientRef, resName, fileName)
            return triggerClientEvent(clientRef, "editor:actionComplete", clientRef)
        end
    end
    local bPath = createBackup(resName, fileName)
    if fileExists(path) then fileDelete(path) end
    local file = fileCreate(path)
    if file then
        fileWrite(file, content)
        fileClose(file)
        addLog(clientRef, "SAVE", resName .. "/" .. fileName, bPath or "")
        if bPath then pruneBackups(resName, fileName) end
        -- refreshing a running resource whose files changed makes MTA restart it, so skip it when auto-restart is off
        if autoRestart then refreshResource(resName) else tagsCache[resName] = nil end
        triggerClientEvent(clientRef, "editor:fileSaved", clientRef, resName, fileName, md5(content))
        triggerClientEvent(clientRef, "editor:actionComplete", clientRef)
        if fileName == "meta.xml" then triggerClientEvent(clientRef, "editor:syncDirectory", clientRef, resName) end
    else
        sendError(clientRef, "Save failed.") 
    end
end)

addEvent("editor:createFile", true)
addEventHandler("editor:createFile", root, function(resName, fileName)
    local clientRef = client
    if not isPlayerAdmin(clientRef) then 
        return sendError(clientRef, "Read-Only: You need to be an ACL Admin to create files!")
    end
    if not isExtensionAllowed(fileName) then
        return sendError(clientRef, "Filetype not supported!")
    end
    if isResourceZipped(resName) then return sendError(clientRef, "Resource is zipped! Unzip it on the server.") end
    local path = ":" .. resName .. "/" .. fileName
    if fileExists(path) then return sendError(clientRef, "File exists!") end
    local file = fileCreate(path)
    if file then
        fileClose(file)
        updateMeta(resName, "add", fileName)
        addLog(clientRef, "CREATE", resName .. "/" .. fileName)
        finishAction(clientRef, resName, "Created: " .. fileName)
    end
end)

addEvent("editor:deleteFile", true)
addEventHandler("editor:deleteFile", root, function(resName, fileName)
    local clientRef = client
    if not isPlayerAdmin(clientRef) then 
        return sendError(clientRef, "Read-Only: You need to be an ACL Admin to delete files!")
    end
    if fileName == "meta.xml" then return sendError(clientRef, "meta.xml cannot be deleted.") end
    if isResourceZipped(resName) then return sendError(clientRef, "Resource is zipped!") end
    local bPath = createBackup(resName, fileName)
    local path = ":" .. resName .. "/" .. fileName
    if fileExists(path) and fileDelete(path) then
        updateMeta(resName, "remove", fileName)
        addLog(clientRef, "DELETE", resName .. "/" .. fileName, bPath or "")
        if bPath then pruneBackups(resName, fileName) end
        finishAction(clientRef, resName, "Deleted: " .. fileName)
    end
end)

addEvent("editor:copyFile", true)
addEventHandler("editor:copyFile", root, function(srcRes, srcFile, tgtRes, tgtFile)
    local clientRef = client
    if not isPlayerAdmin(clientRef) then 
        return sendError(clientRef, "Read-Only: You need to be an ACL Admin to copy files!")
    end
    if srcRes == tgtRes then
        return sendError(clientRef, "Action forbidden: Cannot copy files into the same resource!")
    end
    if not isExtensionAllowed(tgtFile) then
        return sendError(clientRef, "Target filetype not supported!")
    end
    if isResourceZipped(tgtRes) then return sendError(clientRef, "Target resource is zipped!") end
    local srcPath = ":" .. srcRes .. "/" .. srcFile
    local tgtPath = ":" .. tgtRes .. "/" .. tgtFile
    if not fileExists(srcPath) then return sendError(clientRef, "Source file not found.") end
    if fileExists(tgtPath) then createBackup(tgtRes, tgtFile) fileDelete(tgtPath) end
    if fileCopy(srcPath, tgtPath) then
        updateMeta(tgtRes, "add", tgtFile)
        addLog(clientRef, "COPY", srcPath .. " -> " .. tgtPath)
        finishAction(clientRef, tgtRes, "Copied " .. srcFile .. " to " .. tgtRes .. ".")
    else
        sendError(clientRef, "Copy failed: " .. srcFile)
    end
end)

addEvent("editor:copyMultipleFiles", true)
addEventHandler("editor:copyMultipleFiles", root, function(sourceResName, filesData, targetResName)
    local clientRef = client
    if not isPlayerAdmin(clientRef) then 
        return sendError(clientRef, "Read-Only: You need to be an ACL Admin to copy files!")
    end
    if sourceResName == targetResName then
        return sendError(clientRef, "Action forbidden: Cannot copy files into the same resource!")
    end
    if isResourceZipped(targetResName) then
        return sendError(clientRef, "Target resource '" .. targetResName .. "' is a ZIP archive!")
    end
    local files = type(filesData) == "string" and split(filesData, "|") or {}
    local count = 0
    for _, fileName in ipairs(files) do
        if fileName and fileName ~= "" and isExtensionAllowed(fileName) then
            local srcPath = ":" .. sourceResName .. "/" .. fileName
            local tgtPath = ":" .. targetResName .. "/" .. fileName
            if fileExists(srcPath) then
                if fileExists(tgtPath) then createBackup(targetResName, fileName) fileDelete(tgtPath) end
                if fileCopy(srcPath, tgtPath) then
                    updateMeta(targetResName, "add", fileName)
                    count = count + 1
                end
            end
        end
    end
    addLog(clientRef, "MULTI-COPY", "From " .. sourceResName .. " to " .. targetResName .. " (" .. count .. " files)")
    finishAction(clientRef, targetResName, "Successfully copied " .. count .. " files.")
end)

addEvent("editor:renameFile", true)
addEventHandler("editor:renameFile", root, function(resName, oldName, newName)
    local clientRef = client
    if not isPlayerAdmin(clientRef) then 
        return sendError(clientRef, "Read-Only: You need to be an ACL Admin to rename files!")
    end
    if oldName == "meta.xml" then return sendError(clientRef, "meta.xml cannot be renamed.") end
    if not isExtensionAllowed(newName) then
        return sendError(clientRef, "Target filetype not supported!")
    end
    if isResourceZipped(resName) then return sendError(clientRef, "Resource is zipped!") end
    if fileRename(":"..resName.."/"..oldName, ":"..resName.."/"..newName) then
        updateMeta(resName, "rename", newName, oldName)
        addLog(clientRef, "RENAME", oldName .. " -> " .. newName)
        finishAction(clientRef, resName, "Renamed file.")
    end
end)

addEvent("editor:moveFile", true)
addEventHandler("editor:moveFile", root, function(srcRes, srcFile, tgtRes, tgtFile)
    local clientRef = client
    if not isPlayerAdmin(clientRef) then 
        return sendError(clientRef, "Read-Only: You need to be an ACL Admin to move files!")
    end
    if not isExtensionAllowed(tgtFile) then
        return sendError(clientRef, "Target filetype not supported!")
    end
    if srcFile == "meta.xml" then return sendError(clientRef, "meta.xml cannot be moved.") end
    if isResourceZipped(tgtRes) or isResourceZipped(srcRes) then return sendError(clientRef, "Resource is zipped!") end
    if fileExists(":"..tgtRes.."/"..tgtFile) then return sendError(clientRef, tgtFile .. " already exists in " .. tgtRes .. "!") end
    if fileRename(":"..srcRes.."/"..srcFile, ":"..tgtRes.."/"..tgtFile) then
        updateMeta(srcRes, "remove", srcFile)
        updateMeta(tgtRes, "add", tgtFile)
        addLog(clientRef, "MOVE", srcRes .. "/" .. srcFile .. " -> " .. tgtRes)
        refreshResource(tgtRes)
        finishAction(clientRef, srcRes, "Moved " .. srcFile .. " to " .. tgtRes .. ".")
    else
        sendError(clientRef, "Move failed: " .. srcFile)
    end
end)

addEvent("editor:requestLogs", true)
addEventHandler("editor:requestLogs", root, function()
    local clientRef = client
    if not isPlayerAdmin(clientRef) then return end
    dbQuery(function(qh, ply)
        local res = dbPoll(qh, 0)
        triggerClientEvent(ply, "editor:receiveLogs", ply, res)
    end, {clientRef}, db, "SELECT * FROM activity_logs ORDER BY id DESC LIMIT 100")
end)

addEvent("editor:requestBackups", true)
addEventHandler("editor:requestBackups", root, function(resName)
    local clientRef = client
    if not isPlayerAdmin(clientRef) then return end
    dbQuery(function(qh, ply)
        local res = dbPoll(qh, 0)
        triggerClientEvent(ply, "editor:receiveBackups", ply, res)
    end, {clientRef}, db, "SELECT id, time, action, details, extra FROM activity_logs WHERE action IN ('SAVE', 'DELETE') AND details LIKE ? AND extra != '' ORDER BY id DESC LIMIT 50", resName .. "/%")
end)

addEvent("editor:restoreBackup", true)
addEventHandler("editor:restoreBackup", root, function(resName, details, timestamp, directBackupPath)
    local clientRef = client
    if not isPlayerAdmin(clientRef) then 
        return sendError(clientRef, "Read-Only: You need to be an ACL Admin to restore backups!")
    end
    
    local fileName = details:match("^[^/]+/(.+)$") or details
    local safeFileName = fileName:gsub("[\\/]", "_")
    
    local targetBackupFile = nil

    if directBackupPath and directBackupPath ~= "" and fileExists(directBackupPath) then
        targetBackupFile = directBackupPath
    end

    if not targetBackupFile then
        local tsDigits = timestamp:gsub("[^%d]", "")
        local candidateTs = string.format("%s_%s_%s_%s", tsDigits:sub(1,4), tsDigits:sub(5,6), tsDigits:sub(7,8), tsDigits:sub(9,14))
        local exactPath = "backups/" .. resName .. "/" .. safeFileName .. "_" .. candidateTs .. ".backup"
        if fileExists(exactPath) then
            targetBackupFile = exactPath
        end
    end

    if targetBackupFile and fileExists(targetBackupFile) then
        local bFile = fileOpen(targetBackupFile, true)
        local content = fileRead(bFile, fileGetSize(bFile))
        fileClose(bFile)
        
        local path = ":" .. resName .. "/" .. fileName
        if fileExists(path) then fileDelete(path) end
        local nFile = fileCreate(path)
        if nFile then
            fileWrite(nFile, content)
            fileClose(nFile)
            updateMeta(resName, "add", fileName)
            addLog(clientRef, "RESTORE", resName .. "/" .. fileName, targetBackupFile)
            finishAction(clientRef, resName, "Restored backup of: " .. fileName)
        else
            sendError(clientRef, "Failed to restore target file!")
        end
    else
        sendError(clientRef, "Backup file missing on server disk!")
    end
end)