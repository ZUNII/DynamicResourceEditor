-- client.lua

local editorBrowser = nil
local editorGui = nil
local isMinimized = false

local function toggleInput(state)
    guiSetInputEnabled(state)
    guiSetInputMode(state and "no_binds" or "allow_binds")
end

addEventHandler("onClientBrowserInputFocusChanged", root, function(hasFocus)
    guiSetInputEnabled(hasFocus)
end)

function createEditorPanel()
    if editorGui then return true end
    local sw, sh = guiGetScreenSize()
    editorGui = guiCreateBrowser(0, 0, sw, sh, true, true, false)
    if editorGui then
        editorBrowser = guiGetBrowser(editorGui)
        addEventHandler("onClientBrowserCreated", editorGui, function()
            loadBrowserURL(editorBrowser, "http://mta/local/web/editor.html")
            focusBrowser(editorBrowser)
        end)
        guiSetVisible(editorGui, true)
        showCursor(true)
        return true
    end
end

local isSelectingObject = false
local onSelectionClick

function toggleEditor(state, skipResourceFetch)
    if isSelectingObject and state then
        isSelectingObject = false
        unbindKey("mouse1", "down", onSelectionClick)
    end

    if state then
        if not editorGui then 
            createEditorPanel() 
        else
            guiSetVisible(editorGui, true)
            showCursor(true)
            focusBrowser(editorBrowser)
            isMinimized = false
            if not skipResourceFetch then
                triggerServerEvent("editor:requestResources", localPlayer)
                triggerServerEvent("editor:requestPreferences", localPlayer)
            end
        end
        toggleInput(true)
    else
        if editorGui and guiGetVisible(editorGui) then
            guiSetVisible(editorGui, false)
            showCursor(false)
            toggleInput(false)
            isMinimized = true
        end
    end
end

addEvent("editor:forceClose", true)
addEventHandler("editor:forceClose", root, function() toggleEditor(false) end)

bindKey("F2", "down", function()
    local isCurrentlyOpen = (editorGui and guiGetVisible(editorGui))
    if isCurrentlyOpen then
        toggleEditor(false)
        cancelEvent()
    else
        toggleEditor(true)
        cancelEvent()
    end
end)

-- ==========================================
-- SYNC (SERVER -> CEF)
-- ==========================================
addEvent("editor:receiveResources", true)
addEventHandler("editor:receiveResources", root, function(resList, isSuperAdmin, accessLevel, currentVersion)
    if editorBrowser and type(resList) == "table" then
        executeBrowserJavascript(editorBrowser, string.format("setResources(%s, %s, '%s', '%s');", 
            toJSON(resList):sub(2, -2), 
            tostring(isSuperAdmin), 
            tostring(accessLevel), 
            tostring(currentVersion or "2.9")
        ))
    end
end)

addEvent("editor:receiveFiles", true)
addEventHandler("editor:receiveFiles", root, function(filesList)
    if editorBrowser and type(filesList) == "table" then
        executeBrowserJavascript(editorBrowser, "setFiles(" .. toJSON(filesList):sub(2, -2) .. ");")
    end
end)

addEvent("editor:receiveContent", true)
addEventHandler("editor:receiveContent", root, function(content, res, file, hash)
    if not editorBrowser then return end
    content = content or ""
    -- send big files in pieces: one huge executeBrowserJavascript call does not reliably arrive
    executeBrowserJavascript(editorBrowser, "window.contentBuffer = [];")
    local pos, len = 1, #content
    while pos <= len do
        local cut = math.min(pos + 16000, len + 1)
        while cut <= len and cut > pos + 1 and content:byte(cut) >= 0x80 and content:byte(cut) < 0xC0 do cut = cut - 1 end -- never split a UTF-8 character
        executeBrowserJavascript(editorBrowser, "contentBuffer.push(" .. toJSON(content:sub(pos, cut - 1)):sub(2, -2) .. ");")
        pos = cut
    end
    executeBrowserJavascript(editorBrowser, "setEditorContent(contentBuffer.join(''), " .. toJSON(file):sub(2, -2) .. ", " .. toJSON(res):sub(2, -2) .. ", " .. toJSON(hash or ""):sub(2, -2) .. ");")
end)

addEvent("editor:receiveLogs", true)
addEventHandler("editor:receiveLogs", root, function(logs)
    if editorBrowser then executeBrowserJavascript(editorBrowser, "showLogsModal(" .. toJSON(logs or {}):sub(2, -2) .. ");") end
end)

addEvent("editor:receiveBackups", true)
addEventHandler("editor:receiveBackups", root, function(backups)
    if editorBrowser then executeBrowserJavascript(editorBrowser, "showBackupModal(" .. toJSON(backups or {}):sub(2, -2) .. ");") end
end)

addEvent("editor:receiveRecentTargets", true)
addEventHandler("editor:receiveRecentTargets", root, function(recentsList)
    if editorBrowser and type(recentsList) == "table" then
        executeBrowserJavascript(editorBrowser, "receiveRecentTargets(" .. toJSON(recentsList) .. ");")
    end
end)

addEvent("editor:receivePreferences", true)
addEventHandler("editor:receivePreferences", root, function(settingsJSON)
    if editorBrowser and settingsJSON then
        executeBrowserJavascript(editorBrowser, "applyServerPreferences(" .. toJSON(settingsJSON) .. ");")
    end
end)

addEvent("editor:reloadPreferences", true)
addEventHandler("editor:reloadPreferences", root, function()
    triggerServerEvent("editor:requestPreferences", localPlayer)
end)

addEvent("editor:actionComplete", true)
addEventHandler("editor:actionComplete", root, function()
    if editorBrowser then executeBrowserJavascript(editorBrowser, "actionComplete();") end
end)

-- ==========================================
-- FEEDBACK (CEF -> LUA)
-- ==========================================
addEvent("editor:savePreferencesToServer", true)
addEventHandler("editor:savePreferencesToServer", root, function(settingsJSON)
    triggerServerEvent("editor:savePreferences", localPlayer, settingsJSON)
end)

addEvent("editor:onEditorStatus", true)
addEventHandler("editor:onEditorStatus", root, function(text, color)
    if editorBrowser then executeBrowserJavascript(editorBrowser, "updateStatus('"..text.."', '"..color.."')") end
end)

addEvent("editor:onRequestClose", true)
addEventHandler("editor:onRequestClose", root, function() toggleEditor(false) end)

addEvent("editor:onUIReady", true)
addEventHandler("editor:onUIReady", root, function() 
    triggerServerEvent("editor:requestResources", localPlayer)
    triggerServerEvent("editor:requestPreferences", localPlayer)
end)

addEvent("editor:syncDirectory", true)
addEventHandler("editor:syncDirectory", root, function(targetRes)
    local js = targetRes and string.format("syncDirectory('%s');", targetRes) or "syncDirectory();"
    executeBrowserJavascript(editorBrowser, js)
end)

addEvent("editor:checkUpdate", true)
addEventHandler("editor:checkUpdate", root, function() triggerServerEvent("editor:checkUpdate", localPlayer) end)

-- ==========================================
-- INTERFACE EVENTS
-- ==========================================
addEvent("editor:requestFiles", true)
addEventHandler("editor:requestFiles", root, function(res) triggerServerEvent("editor:requestFiles", localPlayer, res) end)

addEvent("editor:requestContent", true)
addEventHandler("editor:requestContent", root, function(res, file) triggerServerEvent("editor:requestContent", localPlayer, res, file) end)

addEvent("editor:saveFile", true)
addEventHandler("editor:saveFile", root, function(res, file, content, autoRestart, baseHash, force)
    if type(file) == "string" and file:find("%.lua$") then
        local func, err = loadstring(content)
        if not func then
            executeBrowserJavascript(editorBrowser, string.format("onSaveFailed(%s, %s, %s);",
                toJSON(res):sub(2, -2), toJSON(file):sub(2, -2), toJSON(tostring(err)):sub(2, -2)))
            return
        end
    end
    -- CEF passes event arguments as strings
    triggerServerEvent("editor:saveFile", localPlayer, res, file, content, tostring(autoRestart) ~= "false", baseHash or "", force == "1")
end)

-- Server -> CEF: save result for the conflict check
addEvent("editor:saveConflict", true)
addEventHandler("editor:saveConflict", root, function(res, file)
    if editorBrowser then executeBrowserJavascript(editorBrowser, string.format("onSaveConflict(%s, %s);", toJSON(res):sub(2, -2), toJSON(file):sub(2, -2))) end
end)

addEvent("editor:fileSaved", true)
addEventHandler("editor:fileSaved", root, function(res, file, hash)
    if editorBrowser then executeBrowserJavascript(editorBrowser, string.format("onFileSaved(%s, %s, %s);", toJSON(res):sub(2, -2), toJSON(file):sub(2, -2), toJSON(hash):sub(2, -2))) end
end)

addEvent("editor:createFile", true)
addEventHandler("editor:createFile", root, function(res, file) triggerServerEvent("editor:createFile", localPlayer, res, file) end)

addEvent("editor:deleteFile", true)
addEventHandler("editor:deleteFile", root, function(res, file) triggerServerEvent("editor:deleteFile", localPlayer, res, file) end)

addEvent("editor:copyFile", true)
addEventHandler("editor:copyFile", root, function(sRes, sFile, tRes, tFile) triggerServerEvent("editor:copyFile", localPlayer, sRes, sFile, tRes, tFile) end)

addEvent("editor:renameFile", true)
addEventHandler("editor:renameFile", root, function(res, old, new) triggerServerEvent("editor:renameFile", localPlayer, res, old, new) end)

addEvent("editor:moveFile", true)
addEventHandler("editor:moveFile", root, function(sRes, sFile, tRes, tFile) triggerServerEvent("editor:moveFile", localPlayer, sRes, sFile, tRes, tFile) end)

addEvent("editor:resourceAction", true)
addEventHandler("editor:resourceAction", root, function(res, action) triggerServerEvent("editor:resourceAction", localPlayer, res, action) end)

addEvent("editor:requestAllFiles", true)
addEventHandler("editor:requestAllFiles", root, function() triggerServerEvent("editor:requestAllFiles", localPlayer) end)

addEvent("editor:receiveAllFiles", true)
addEventHandler("editor:receiveAllFiles", root, function(list)
    if editorBrowser and type(list) == "table" then executeBrowserJavascript(editorBrowser, "receiveAllFiles(" .. toJSON(list):sub(2, -2) .. ");") end
end)

addEvent("editor:requestLogs", true)
addEventHandler("editor:requestLogs", root, function() triggerServerEvent("editor:requestLogs", localPlayer) end)

addEvent("editor:requestBackups", true)
addEventHandler("editor:requestBackups", root, function(res) triggerServerEvent("editor:requestBackups", localPlayer, res) end)

addEvent("editor:restoreBackup", true)
addEventHandler("editor:restoreBackup", root, function(res, details, ts, extraPath) 
    triggerServerEvent("editor:restoreBackup", localPlayer, res, details, ts, extraPath) 
end)

addEvent("editor:copyMultipleFiles", true)
addEventHandler("editor:copyMultipleFiles", root, function(sRes, filesData, tRes) 
    triggerServerEvent("editor:copyMultipleFiles", localPlayer, sRes, filesData, tRes) 
end)

-- ==========================================
-- MATHEMATICAL UTILITIES & OBJECT / MARKER PICKER
-- ==========================================
local function getDistanceToRay(px, py, pz, rx1, ry1, rz1, rx2, ry2, rz2)
    local dx, dy, dz = rx2 - rx1, ry2 - ry1, rz2 - rz1
    local magSq = dx * dx + dy * dy + dz * dz
    if magSq == 0 then return 999999 end
    local u = ((px - rx1) * dx + (py - ry1) * dy + (pz - rz1) * dz) / magSq
    if u < 0 then u = 0 elseif u > 1 then u = 1 end
    local nx, ny, nz = rx1 + u * dx, ry1 + u * dy, rz1 + u * dz
    return getDistanceBetweenPoints3D(px, py, pz, nx, ny, nz)
end

local function findMarkerTarget(cx, cy, cz, ex, ey, ez)
    local bestScore = math.huge
    local chosenElement = nil

    local markerCandidates = {}
    for _, marker in ipairs(getElementsByType("marker")) do 
        table.insert(markerCandidates, marker) 
    end
    
    local kmstTypes = {"jump", "teleport", "slowmotion", "environment", "camera", "fx"}
    for _, cType in ipairs(kmstTypes) do
        for _, el in ipairs(getElementsByType(cType)) do
            table.insert(markerCandidates, el)
            for _, child in ipairs(getElementChildren(el)) do 
                table.insert(markerCandidates, child) 
            end
        end
    end

    for _, el in ipairs(markerCandidates) do
        if isElement(el) then
            local px, py, pz = getElementPosition(el)
            local distFromCam = getDistanceBetweenPoints3D(cx, cy, cz, px, py, pz)
            if distFromCam < 1000 then
                local rayDist = getDistanceToRay(px, py, pz, cx, cy, cz, ex, ey, ez)
                local size = tonumber(getElementData(el, "size")) or (getElementType(el) == "marker" and getMarkerSize(el)) or 2.25
                -- tolerance grows with distance (~1.5 degrees of aim) so far markers stay clickable
                local threshold = math.max(3.5, size * 1.8, distFromCam * 0.026)
                local score = rayDist / threshold
                if score <= 1 and score < bestScore then
                    bestScore = score
                    chosenElement = el
                end
            end
        end
    end
    
    return chosenElement
end

local function findObjectTarget(cx, cy, cz, ex, ey, ez)
    local hit, hx, hy, hz, hitEl = processLineOfSight(cx, cy, cz, ex, ey, ez, true, true, true, true, true, false, false, false, localPlayer)
    if hit and hitEl and isElement(hitEl) and getElementType(hitEl) == "object" then 
        return hitEl 
    end

    local bestDist = 999999
    local chosenElement = nil
    for _, obj in ipairs(getElementsByType("object", root, true)) do
        local ox, oy, oz = getElementPosition(obj)
        local distFromCam = getDistanceBetweenPoints3D(cx, cy, cz, ox, oy, oz)
        if distFromCam < 300 then
            local rayDist = getDistanceToRay(ox, oy, oz, cx, cy, cz, ex, ey, ez)
            if rayDist < 3.0 and rayDist < bestDist then
                bestDist = rayDist
                chosenElement = obj
            end
        end
    end
    return chosenElement
end

local function getElementProperties(element)
    local targetEl = element
    local parent = getElementParent(element)
    local parentType = parent and tostring(getElementType(parent)):lower() or ""
    
    local customTypes = {["jump"]=true, ["teleport"]=true, ["slowmotion"]=true, ["environment"]=true, ["camera"]=true, ["fx"]=true, ["advancedobject"]=true, ["movingobject"]=true}
    if customTypes[parentType] then 
        targetEl = parent 
    end

    local elType = tostring(getElementType(targetEl)):lower()
    local edID = getElementData(targetEl, "id") or getElementID(targetEl) or getElementData(element, "id") or getElementID(element) or ""

    local posX, posY, posZ = getElementPosition(element)
    if posX == 0 and posY == 0 and posZ == 0 then
        posX, posY, posZ = getElementPosition(targetEl)
    end

    local isMarkerLike = (elType == "marker" or elType == "jump" or elType == "teleport" or elType == "slowmotion" or elType == "environment" or elType == "camera")
    local markerType = getElementData(targetEl, "type") or getElementData(element, "type") or (elType == "marker" and getMarkerType(element)) or "corona"
    local markerSize = tonumber(getElementData(targetEl, "size")) or tonumber(getElementData(element, "size")) or (elType == "marker" and getMarkerSize(element)) or 2.25

    local vx = tonumber(getElementData(targetEl, "velocityX")) or tonumber(getElementData(element, "velocityX")) or 0
    local vy = tonumber(getElementData(targetEl, "velocityY")) or tonumber(getElementData(element, "velocityY")) or 0
    local vz = tonumber(getElementData(targetEl, "velocityZ")) or tonumber(getElementData(element, "velocityZ")) or 0

    local rotX, rotY, rotZ = 0, 0, 0
    if not isMarkerLike then
        rotX = tonumber(getElementData(targetEl, "rotX")) or 0
        rotY = tonumber(getElementData(targetEl, "rotY")) or 0
        rotZ = tonumber(getElementData(targetEl, "rotZ")) or 0
        if rotX == 0 and rotY == 0 and rotZ == 0 then
            local rx, ry, rz = getElementRotation(element)
            rotX, rotY, rotZ = tonumber(rx) or 0, tonumber(ry) or 0, tonumber(rz) or 0
        end
    end

    local modelIdentifier = "0"
    if isMarkerLike then
        modelIdentifier = string.format("%s (%s)", markerType, elType:upper())
    elseif string.find(elType, "object") then
        local mID = getElementData(targetEl, "model") or getElementModel(element)
        modelIdentifier = tostring(mID or 0)
    else
        modelIdentifier = elType
    end

    if edID and edID ~= "" then
        modelIdentifier = modelIdentifier .. " [" .. tostring(edID) .. "]"
    end

    return {
        name = modelIdentifier,
        x = posX, y = posY, z = posZ,
        rx = rotX, ry = rotY, rz = rotZ,
        isMarker = isMarkerLike,
        markerType = tostring(markerType),
        size = markerSize,
        isJump = (elType == "jump"),
        vx = vx, vy = vy, vz = vz
    }
end

onSelectionClick = function()
    if not isSelectingObject then return end
    isSelectingObject = false
    unbindKey("mouse1", "down", onSelectionClick)

    local cx, cy, cz, lx, ly, lz = getCameraMatrix()
    local dirX, dirY, dirZ = lx - cx, ly - cy, lz - cz
    local len = math.sqrt(dirX*dirX + dirY*dirY + dirZ*dirZ)
    if len > 0 then dirX, dirY, dirZ = dirX/len, dirY/len, dirZ/len else dirX, dirY, dirZ = 0, 1, 0 end

    local rayEndDist = 1000
    local ex, ey, ez = cx + (dirX * rayEndDist), cy + (dirY * rayEndDist), cz + (dirZ * rayEndDist)

    local targetElement = findMarkerTarget(cx, cy, cz, ex, ey, ez)
    if not targetElement then
        targetElement = findObjectTarget(cx, cy, cz, ex, ey, ez)
    end

    setTimer(function()
        if targetElement and isElement(targetElement) then
            local p = getElementProperties(targetElement)
            toggleEditor(true, true)
            setTimer(function()
                if isElement(editorBrowser) then
                    local payloadJSON = toJSON(p):sub(2, -2)
                    executeBrowserJavascript(editorBrowser, string.format("showInspectedElement(%s);", payloadJSON))
                end
            end, 150, 1)
        else
            toggleEditor(true)
        end
    end, 100, 1)
end

addEvent("editor:onStartObjectSelection", true)
addEventHandler("editor:onStartObjectSelection", root, function()
    isSelectingObject = true
    toggleEditor(false)
    showCursor(false)
    setTimer(function()
        if isSelectingObject then
            bindKey("mouse1", "down", onSelectionClick)
        end
    end, 150, 1)
end)