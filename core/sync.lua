--[[
    Komga Sync & Matching Engine
    Coordinates progress updates and book file acquisition.
--]]

local logger = require("logger")
local UIManager = require("ui/uimanager")

local KomgaSync = {}

function KomgaSync:new(plugin)
    local o = {
        plugin = plugin,
        bg_processes = {},
        bg_collector_scheduled = false
    }
    return setmetatable(o, { __index = self })
end

-- Helper to get custom_metadata.lua file paths
local function get_custom_metadata_paths(filepath)
    -- Try replacing extension (e.g. .cbz -> .sdr)
    local sdr_dir1 = filepath:gsub("%.%w+$", "") .. ".sdr"
    local path1 = sdr_dir1 .. "/custom_metadata.lua"
    
    -- Try appending .sdr (e.g. .cbz -> .cbz.sdr)
    local sdr_dir2 = filepath .. ".sdr"
    local path2 = sdr_dir2 .. "/custom_metadata.lua"
    
    return path1, path2
end

-- Helper to recursively serialize Lua values to a string
local function serialize_value(v, indent_level)
    indent_level = indent_level or 1
    local indent = string.rep("    ", indent_level)
    if type(v) == "string" then
        return string.format("%q", v)
    elseif type(v) == "number" or type(v) == "boolean" then
        return tostring(v)
    elseif type(v) == "table" then
        local parts = {}
        table.insert(parts, "{\n")
        for k2, v2 in pairs(v) do
            local key_str
            if type(k2) == "string" then
                key_str = string.format("[%q]", k2)
            else
                key_str = string.format("[%s]", tostring(k2))
            end
            local val_str = serialize_value(v2, indent_level + 1)
            if val_str then
                table.insert(parts, string.format("%s    %s = %s,\n", indent, key_str, val_str))
            end
        end
        table.insert(parts, indent .. "}")
        return table.concat(parts)
    else
        return nil
    end
end

-- Helper to load custom_metadata.lua table directly using standard Lua
local function load_custom_metadata(filepath)
    local path1, path2 = get_custom_metadata_paths(filepath)
    for _, path in ipairs({path1, path2}) do
        local f = io.open(path, "r")
        if f then
            f:close()
            logger.info("[Komga Sync] Found custom_metadata.lua file at:", path)
            local func, err = loadfile(path)
            if func then
                local ok, data = pcall(func)
                if ok and type(data) == "table" then
                    logger.info("[Komga Sync] Successfully loaded custom metadata table from:", path)
                    for k, v in pairs(data) do
                        logger.info("[Komga Sync] custom_metadata key:", tostring(k), "value_type:", type(v), "value:", tostring(v))
                    end
                    return data, path
                else
                    logger.warn("[Komga Sync] Failed to run custom metadata file:", tostring(err or data))
                end
            else
                logger.warn("[Komga Sync] Failed to load custom metadata file:", tostring(err))
            end
        end
    end
    return nil
end

-- Helper to save a key-value pair to custom_metadata.lua
local function save_custom_metadata(filepath, key_or_table, value)
    local path1, _ = get_custom_metadata_paths(filepath)
    local data = {}
    local loaded_data, found_path = load_custom_metadata(filepath)
    if loaded_data then
        data = loaded_data
        path1 = found_path or path1
    end
    
    if type(key_or_table) == "table" then
        for k, v in pairs(key_or_table) do
            data[k] = v
        end
    else
        data[key_or_table] = value
    end
    
    local util = pcall(require, "util") and require("util")
    if util and util.makePath then
        local dir = path1:match("(.*)/[^/]+")
        if dir then pcall(util.makePath, dir .. "/") end
    end
    
    local f_write, err = io.open(path1, "w")
    if f_write then
        f_write:write("return {\n")
        for k, v in pairs(data) do
            local val_str = serialize_value(v, 1)
            if val_str then
                f_write:write(string.format("    [%q] = %s,\n", k, val_str))
            end
        end
        f_write:write("}\n")
        f_write:close()
        logger.info("[Komga Sync] Successfully wrote custom_metadata to:", path1)
        return true
    else
        logger.warn("[Komga Sync] Failed to open custom_metadata.lua for writing:", tostring(err))
        return false
    end
end

-- Helper to save book metadata both to KOReader's docsettings and to custom_metadata.lua
local function save_book_metadata(plugin, filepath, book, series_title)
    if not filepath or not book then return end
    
    local DocSettings = require("docsettings")
    local custom_doc_settings = DocSettings.openSettingsFile and DocSettings:openSettingsFile(filepath)
    
    local custom_props = {}
    local doc_props = {}
    if custom_doc_settings then
        custom_props = custom_doc_settings:readSetting("custom_props") or {}
        doc_props = custom_doc_settings:readSetting("doc_props") or {}
    end
    
    if type(book.metadata) == "table" then
        if type(book.metadata.title) == "string" and book.metadata.title ~= "" then
            custom_props.title = book.metadata.title
            doc_props.title = book.metadata.title
        end
        if type(book.metadata.summary) == "string" and book.metadata.summary ~= "" then
            custom_props.description = book.metadata.summary
            doc_props.description = book.metadata.summary
        end
        if book.metadata.number ~= nil then
            custom_props.series_index = tostring(book.metadata.number)
            doc_props.series_index = tostring(book.metadata.number)
        elseif book.metadata.numberSort ~= nil then
            custom_props.series_index = tostring(book.metadata.numberSort)
            doc_props.series_index = tostring(book.metadata.numberSort)
        end
        local author_names = plugin:authorNames(book.metadata.authors)
        if #author_names > 0 then
            custom_props.authors = table.concat(author_names, ", ")
            doc_props.authors = table.concat(author_names, ", ")
        end
    end
    
    local s_title = series_title or book.seriesTitle
    if s_title and s_title ~= "" then
        custom_props.series = s_title
        doc_props.series = s_title
    end
    
    if custom_doc_settings then
        custom_doc_settings:saveSetting("komga_book_id", book.id)
        if custom_doc_settings.flushCustomMetadata then
            custom_doc_settings:saveSetting("custom_props", custom_props)
            custom_doc_settings:saveSetting("doc_props", doc_props)
            custom_doc_settings:flushCustomMetadata(filepath)
        else
            custom_doc_settings:saveSetting("custom_props", custom_props)
            custom_doc_settings:saveSetting("doc_props", doc_props)
            if custom_doc_settings.flush then custom_doc_settings:flush() end
        end
    end
    
    -- Save directly to custom_metadata.lua for maximum reliability and direct fallback loading
    save_custom_metadata(filepath, {
        komga_book_id = book.id,
        custom_props = custom_props,
        doc_props = doc_props
    })
end

-- Helper to find or cache book matching
function KomgaSync:getOrMatchBook(filepath)
    if not self.plugin.api or not filepath then
        return nil, "Plugin not configured."
    end
    
    local cached_id = self.plugin.settings.matched_books_cache[filepath]
    if cached_id then
        return cached_id
    end

    -- Try reading from KOReader's document metadata (.sdr)
    local DocSettings = require("docsettings")
    logger.info("[Komga Sync] getOrMatchBook for filepath:", filepath)
    logger.info("[Komga Sync] DocSettings module loaded. Type:", type(DocSettings))
    logger.info("[Komga Sync] DocSettings.openSettingsFile exists:", type(DocSettings.openSettingsFile) == "function")

    local custom_doc_settings = nil
    if DocSettings.openSettingsFile then
        local ok, res = pcall(DocSettings.openSettingsFile, DocSettings, filepath)
        logger.info("[Komga Sync] pcall openSettingsFile ok:", ok, "result:", tostring(res))
        if ok and res then
            custom_doc_settings = res
        end
    end
    if custom_doc_settings then
        local meta_id = custom_doc_settings:readSetting("komga_book_id") 
            or custom_doc_settings:readSetting("komga_id")
        logger.info("[Komga Sync] custom_doc_settings komga_book_id / komga_id:", tostring(meta_id))
        if meta_id and meta_id ~= "" then
            logger.info("[Komga Sync] Matched via custom_doc_settings:", meta_id)
            self.plugin.settings.matched_books_cache[filepath] = meta_id
            self.plugin:saveSettings()
            return meta_id
        end
    else
        logger.info("[Komga Sync] No custom_doc_settings loaded.")
    end

    -- Fallback: Directly read custom_metadata.lua using standard Lua
    local custom_metadata = load_custom_metadata(filepath)
    if custom_metadata then
        local meta_id = custom_metadata.komga_book_id or custom_metadata.komga_id
        if meta_id and meta_id ~= "" then
            logger.info("[Komga Sync] Matched via custom_metadata.lua table fallback:", meta_id)
            self.plugin.settings.matched_books_cache[filepath] = meta_id
            self.plugin:saveSettings()
            return meta_id
        end
    end

    -- Skip sidecar creation if it doesn't already exist
    local has_sidecar = false
    if DocSettings.hasSidecarFile then
        local ok, res = pcall(DocSettings.hasSidecarFile, DocSettings, filepath)
        logger.info("[Komga Sync] hasSidecarFile ok:", ok, "result:", tostring(res))
        if ok then
            has_sidecar = res
        end
    else
        logger.info("[Komga Sync] DocSettings.hasSidecarFile does not exist.")
    end
    
    local doc_settings = nil
    if has_sidecar or not DocSettings.hasSidecarFile then
        local ok, res = pcall(DocSettings.open, DocSettings, filepath)
        logger.info("[Komga Sync] pcall open ok:", ok, "result:", tostring(res))
        if ok and res then
            doc_settings = res
        end
    end
    if doc_settings then
        local meta_id = doc_settings:readSetting("komga_book_id") 
            or doc_settings:readSetting("komga_id") 
        logger.info("[Komga Sync] doc_settings komga_book_id / komga_id:", tostring(meta_id))
        if meta_id and meta_id ~= "" then
            logger.info("[Komga Sync] Matched via doc_settings:", meta_id)
            self.plugin.settings.matched_books_cache[filepath] = meta_id
            self.plugin:saveSettings()
            return meta_id
        end
    else
        logger.info("[Komga Sync] No doc_settings loaded.")
    end
    
    logger.info("[Komga Sync] getOrMatchBook returning nil (Not linked)")
    return nil, "Not linked"
end

local function get_series_from_metadata(filepath, doc)
    local DocSettings = require("docsettings")
    logger.info("[Komga Sync] get_series_from_metadata for filepath:", filepath)
    logger.info("[Komga Sync] DocSettings.openSettingsFile exists:", type(DocSettings.openSettingsFile) == "function")

    local custom_doc_settings = nil
    if DocSettings.openSettingsFile then
        local ok, res = pcall(DocSettings.openSettingsFile, DocSettings, filepath)
        logger.info("[Komga Sync] get_series_from_metadata pcall openSettingsFile ok:", ok, "result:", tostring(res))
        if ok and res then
            custom_doc_settings = res
        end
    end
    if custom_doc_settings then
        local doc_props = custom_doc_settings:readSetting("doc_props") or {}
        logger.info("[Komga Sync] doc_props series:", tostring(doc_props.series))
        if doc_props.series and doc_props.series ~= "" then
            return doc_props.series
        end
        local custom_props = custom_doc_settings:readSetting("custom_props") or {}
        logger.info("[Komga Sync] custom_props series:", tostring(custom_props.series))
        if custom_props.series and custom_props.series ~= "" then
            return custom_props.series
        end
    else
        logger.info("[Komga Sync] No custom_doc_settings loaded for series retrieval.")
    end

    -- Direct load custom_metadata.lua fallback for series metadata
    local custom_metadata = load_custom_metadata(filepath)
    if custom_metadata then
        if custom_metadata.series and custom_metadata.series ~= "" then
            logger.info("[Komga Sync] Found series in custom_metadata table:", tostring(custom_metadata.series))
            return custom_metadata.series
        end
        local doc_props = custom_metadata.doc_props or {}
        if doc_props.series and doc_props.series ~= "" then
            logger.info("[Komga Sync] Found series in custom_metadata.doc_props table:", tostring(doc_props.series))
            return doc_props.series
        end
        local custom_props = custom_metadata.custom_props or {}
        if custom_props.series and custom_props.series ~= "" then
            logger.info("[Komga Sync] Found series in custom_metadata.custom_props table:", tostring(custom_props.series))
            return custom_props.series
        end
    end

    if doc and doc.getProps then
        local success, props = pcall(doc.getProps, doc)
        logger.info("[Komga Sync] getProps ok:", success)
        if success and props then
            logger.info("[Komga Sync] props.series:", tostring(props.series))
            if props.series and props.series ~= "" then
                return props.series
            end
        end
    end
    logger.info("[Komga Sync] get_series_from_metadata returning nil")
    return nil
end

-- Matches the current open book manual
function KomgaSync:matchCurrentBook()
    local doc = self.plugin.ui and self.plugin.ui.document
    local _ = self.plugin.i18n._
    local T = self.plugin.i18n.T
    if not doc or not doc.file then
        self.plugin:notify(_("No active book open to match."), "error")
        return
    end

    local filepath = doc.file
    local filename = filepath:match("([^/\\]+)$") or filepath
    local parent_dir = filepath:match("([^/\\]+)[/\\][^/\\]+$") or ""

    local InfoMessage = require("ui/widget/infomessage")
    local search_msg = InfoMessage:new{ text = "[Komga] " .. T(_("Searching Komga for: %1"), filename) }
    UIManager:show(search_msg)

    local results, err
    local matched_series_id = nil

    -- a. First search the parent folder as the series
    if parent_dir ~= "" then
        local s_results, s_err = self.plugin.api:search_series(parent_dir)
        if s_results and s_results.content and #s_results.content > 0 then
            local p_lower = parent_dir:lower()
            for _, s in ipairs(s_results.content) do
                local s_name = s.name or ""
                local s_title = (s.metadata and s.metadata.title) or ""
                if s_name:lower() == p_lower or s_title:lower() == p_lower then
                    matched_series_id = s.id
                    break
                end
            end
            if not matched_series_id then
                matched_series_id = s_results.content[1].id
            end
        end
    end

    -- If not look at book metadata for series and search for series
    if not matched_series_id then
        local meta_series = get_series_from_metadata(filepath, doc)
        if meta_series and meta_series ~= "" then
            local s_results, s_err = self.plugin.api:search_series(meta_series)
            if s_results and s_results.content and #s_results.content > 0 then
                local ms_lower = meta_series:lower()
                for _, s in ipairs(s_results.content) do
                    local s_name = s.name or ""
                    local s_title = (s.metadata and s.metadata.title) or ""
                    if s_name:lower() == ms_lower or s_title:lower() == ms_lower then
                        matched_series_id = s.id
                        break
                    end
                end
                if not matched_series_id then
                    matched_series_id = s_results.content[1].id
                end
            end
        end
    end

    -- b. If there is a matched series, search filename in that series using the search API.
    if matched_series_id then
        local s_books, s_err = self.plugin.api:search_books(filename, matched_series_id)
        if s_books and s_books.content and #s_books.content > 0 then
            results = s_books
        end
    end

    -- c. If a / b failed, then we search the filename itself.
    if not results or not results.content or #results.content == 0 then
        results, err = self.plugin.api:search_books(filename)
    end

    if search_msg then
        UIManager:close(search_msg)
    end

    if not results or not results.content or #results.content == 0 then
        self.plugin:notify(_("No matching book found on Komga server"), "error")
        return
    end

    local ButtonDialog = require("ui/widget/buttondialog")
    local UIManager = require("ui/uimanager")

    local total_books = #results.content
    local page_size = 10
    local total_pages = math.ceil(total_books / page_size)

    local dialog
    local function showPage(page_num)
        local start_idx = (page_num - 1) * page_size + 1
        local end_idx = math.min(start_idx + page_size - 1, total_books)

        local buttons = {}
        for i = start_idx, end_idx do
            local book = results.content[i]
            local series = book.seriesTitle or book.seriesName or ""
            local title = (book.metadata and book.metadata.title) or book.name or "Untitled"
            local label = ""
            if series ~= "" then
                label = "[" .. series .. "] " .. title
            else
                label = title
            end

            table.insert(buttons, {
                {
                    text = label,
                    callback = function()
                        UIManager:close(dialog)
                        self.plugin.settings.matched_books_cache[filepath] = book.id
                        self.plugin:saveSettings()
                        
                        pcall(save_book_metadata, self.plugin, filepath, book)
                        
                        self.plugin:notify(T(_("Matched with: %1"), label), "info")
                    end
                }
            })
        end

        -- Add navigation row if we have multiple pages
        local nav_buttons = {}
        if page_num > 1 then
            table.insert(nav_buttons, {
                text = "<< " .. _("Prev"),
                callback = function()
                    UIManager:close(dialog)
                    showPage(page_num - 1)
                end
            })
        end
        if page_num < total_pages then
            table.insert(nav_buttons, {
                text = _("Next") .. " >>",
                callback = function()
                    UIManager:close(dialog)
                    showPage(page_num + 1)
                end
            })
        end

        if #nav_buttons > 0 then
            table.insert(buttons, nav_buttons)
        end

        -- Add a Cancel button
        table.insert(buttons, {
            {
                text = _("Cancel"),
                callback = function()
                    UIManager:close(dialog)
                end
            }
        })

        local title_text = _("Select Matching Komga Book")
        if total_pages > 1 then
            title_text = title_text .. " (" .. page_num .. "/" .. total_pages .. ")"
        end

        dialog = ButtonDialog:new{
            title = title_text,
            buttons = buttons
        }
        UIManager:show(dialog)
    end

    showPage(1)
end

-- Unlinks the current open book from Komga
function KomgaSync:unlinkCurrentBook()
    local doc = self.plugin.ui and self.plugin.ui.document
    local _ = self.plugin.i18n._
    if not doc or not doc.file then
        self.plugin:notify(_("No active book open to unlink."), "error")
        return
    end

    local filepath = doc.file
    self.plugin.settings.matched_books_cache[filepath] = nil
    self.plugin:saveSettings()

    pcall(function()
        local DocSettings = require("docsettings")
        local custom_doc_settings = DocSettings.openSettingsFile and DocSettings:openSettingsFile(filepath)
        if custom_doc_settings then
            custom_doc_settings:saveSetting("komga_book_id", nil)
            if custom_doc_settings.flush then custom_doc_settings:flush() end
        end
        save_custom_metadata(filepath, "komga_book_id", nil)
    end)

    self.plugin:notify(_("Unlinked from Komga successfully."), "info")
end

-- Sync progress from Komga
function KomgaSync:pullProgress(ui, is_manual, ensure_networking)
    if not self.plugin.settings.use_komga_sync then return false end
    if not self.plugin.api or not ui or not ui.document then return false end
    
    local filepath = ui.document.file
    if not filepath then return false end
    
    local book_id, err = self:getOrMatchBook(filepath)
    local _ = self.plugin.i18n._
    local T = self.plugin.i18n.T
    
    if not book_id then
        if is_manual then self.plugin:notify(_("Click 'Match' first."), "error") end
        return false
    end
    
    local function do_pull()
        logger.info("KomgaSync: Executing pullProgress for book", book_id)
        
        local progress, p_err = self.plugin.api:get_read_progress(book_id)
        if p_err then 
            logger.err("KomgaSync: Failed to pull progress -", tostring(p_err))
            if is_manual then
                self.plugin:notify(T(_("Failed to pull progress - %1"), tostring(p_err)), "error")
            end
            return false -- FAILED to get komga progress
        end
        if type(progress) ~= "table" then
            logger.info("KomgaSync: Book found but no progress recorded on server (progress type is", type(progress), ")")
            return true
        end
        
        logger.info("KomgaSync: Pulled progress from server:", progress.page or "None")
        
        if not progress.page then 
            logger.info("KomgaSync: Book found but progress.page is missing")
            return true -- Server responded successfully but 0% progress
        end
        
        local remote_page = progress.page
        local current_page = ui.view and ui.view.state and ui.view.state.page or 1
        
        if remote_page == current_page then
            if is_manual then self.plugin:notify(_("Already at server progress"), "info") end
            return true
        end
        
        local PluginLoader = require("pluginloader")
        local kosync = PluginLoader:getPluginInstance("kosync")
        
        local strategy
        local text
        if remote_page > current_page then
            strategy = (kosync and kosync.settings.sync_forward) or 1
            text = T(_("Server is ahead (Page %1). Jump?"), remote_page)
        else
            strategy = (kosync and kosync.settings.sync_backward) or 1
            text = T(_("Server is behind (Page %1). Jump?"), remote_page)
        end
        
        if strategy == 1 then -- Prompt
            local ConfirmBox = require("ui/widget/confirmbox")
            local UIManager = require("ui/uimanager")
            local Event = require("ui/event")
            UIManager:show(ConfirmBox:new{
                text = text,
                ok_callback = function()
                    UIManager:broadcastEvent(Event:new("GotoPage", remote_page))
                end,
            })
        elseif strategy == 2 then -- Silently update
            local UIManager = require("ui/uimanager")
            local Event = require("ui/event")
            UIManager:broadcastEvent(Event:new("GotoPage", remote_page))
            if is_manual then self.plugin:notify(T(_("Jumped to Page %1"), remote_page), "info") end
        end
        
        return true
    end

    local NetworkMgr = require("ui/network/manager")
    if not NetworkMgr:isOnline() then
        if is_manual then
            if NetworkMgr:willRerunWhenOnline(do_pull) then
                logger.info("KomgaSync: Network offline, manual pullProgress queued for when online.")
                return false
            end
        else
            logger.info("KomgaSync: Network offline, silently skipping background pullProgress.")
            return false
        end
    end

    return do_pull()
end

-- Push progress to Komga
-- Returns true once Komga has accepted the progress, false otherwise.
function KomgaSync:pushProgress(book_id, current_page, total_pages, is_quiet)
    if not self.plugin.api then return false end
    local completed = current_page >= total_pages
    local success, err = self.plugin.api:patch_read_progress(book_id, current_page, completed)
    if success then
        logger.info("[Komga Sync] Saved page " .. current_page)
        if self.plugin.bookshelf and self.plugin.bookshelf.updateBookProgress then
            pcall(self.plugin.bookshelf.updateBookProgress, book_id, current_page, completed)
        end
        return true
    end
    logger.err("[Komga Sync] Save failed: " .. tostring(err))
    return false
end

-- Returns true once Komga has accepted the progress; false when the book isn't
-- matched, the device is offline, or Komga refused it.
function KomgaSync:pushProgressForDocument(ui, is_quiet, ensure_networking)
    if not self.plugin.api or not ui or not ui.document then return false end
    local filepath = ui.document.file
    if not filepath then return false end

    local book_id = self:getOrMatchBook(filepath)
    if not book_id then return false end
    
    local current_page = ui.view and ui.view.state and ui.view.state.page or 1
    local total_pages = ui.view and ui.view.state and ui.view.state.page_count or (ui.document and ui.document.getPageCount and ui.document:getPageCount()) or current_page
    
    local NetworkMgr = require("ui/network/manager")
    if not NetworkMgr:isOnline() then
        logger.info("KomgaSync: Network offline, silently skipping pushProgressForDocument.")
        return false
    end

    logger.info("KomgaSync: Executing pushProgress for book", book_id, "page", current_page)
    return self:pushProgress(book_id, current_page, total_pages, is_quiet)
end

-- Page image media types that KOReader (MuPDF) cannot natively render in CBZ/CBR,
-- which Komga can transcode on the fly via GET /api/v1/books/{id}/pages/{n}?convert=...
local UNSUPPORTED_PAGE_MEDIA_TYPES = {
    ["image/avif"] = true,
    ["image/avif-sequence"] = true,
    ["image/heif"] = true,
    ["image/heic"] = true,
    ["image/jxl"] = true,
}

local MEDIA_TYPE_TO_EXT = {
    ["image/jpeg"] = "jpg",
    ["image/jpg"] = "jpg",
    ["image/pjpeg"] = "jpg",
    ["image/png"] = "png",
    ["image/x-png"] = "png",
    ["image/webp"] = "webp",
    ["image/gif"] = "gif",
    ["image/bmp"] = "bmp",
    ["image/x-ms-bmp"] = "bmp",
    ["image/tiff"] = "tif",
    ["image/jp2"] = "jp2",
    ["image/jpx"] = "jp2",
}

local function normalize_media_type(mt)
    if type(mt) ~= "string" then return nil end
    mt = mt:match("^%s*([^;%s]+)")
    return mt and mt:lower() or nil
end

local function is_unsupported_page_media_type(mt)
    local norm = normalize_media_type(mt)
    return norm ~= nil and UNSUPPORTED_PAGE_MEDIA_TYPES[norm] == true
end

-- Returns true if the book is a comic archive whose pages can be inspected and
-- repacked into a CBZ. PDFs and EPUBs are left untouched.
local function is_convertible_comic_book(book)
    if type(book) ~= "table" or type(book.id) ~= "string" or book.id == "" then
        return false
    end
    local media = type(book.media) == "table" and book.media or nil
    if media then
        if media.mediaProfile == "PDF" or media.mediaProfile == "EPUB" then
            return false
        end
        local mt = normalize_media_type(media.mediaType)
        if mt == "application/pdf" or mt == "application/epub+zip" then
            return false
        end
    end
    return true
end

-- Converted comic archives are always written as .cbz (e.g. a .cbr containing AVIF
-- becomes .cbz once repacked via libarchive zip writer).
local function to_cbz_path(local_path, filename)
    if type(local_path) ~= "string" then return local_path, filename end
    if local_path:sub(-4):lower() == ".cbz" then
        return local_path, filename
    end
    local cbz_path
    if local_path:match("%.[^/%.]+$") then
        cbz_path = local_path:gsub("%.[^/%.]+$", ".cbz")
    else
        cbz_path = local_path .. ".cbz"
    end
    local cbz_filename = filename
    if type(filename) == "string" then
        if filename:match("%.[^/%.]+$") then
            cbz_filename = filename:gsub("%.[^/%.]+$", ".cbz")
        else
            cbz_filename = filename .. ".cbz"
        end
    end
    return cbz_path, cbz_filename
end

-- Check whether a path exists on disk, or its converted .cbz counterpart if the
-- expected raw format was not .cbz (e.g. .cbr converted to .cbz).
local function resolve_existing_file(local_path)
    if type(local_path) ~= "string" or local_path == "" then return nil end
    local lfs = require("libs/libkoreader-lfs")
    if lfs.attributes(local_path, "mode") == "file" then
        return local_path
    end
    local cbz_path = to_cbz_path(local_path)
    if cbz_path ~= local_path and lfs.attributes(cbz_path, "mode") == "file" then
        return cbz_path
    end
    return nil
end

local function extension_for_page(page, convert_format, response_content_type)
    if convert_format == "jpeg" then return "jpg" end
    if convert_format == "png" then return "png" end
    local ct = normalize_media_type(response_content_type)
    if ct and MEDIA_TYPE_TO_EXT[ct] then
        return MEDIA_TYPE_TO_EXT[ct]
    end
    local mt = type(page) == "table" and normalize_media_type(page.mediaType) or nil
    if mt and MEDIA_TYPE_TO_EXT[mt] then
        return MEDIA_TYPE_TO_EXT[mt]
    end
    if type(page) == "table" and type(page.fileName) == "string" then
        local ext = page.fileName:match("%.([a-zA-Z0-9]+)$")
        if ext and ext ~= "" then
            return ext:lower()
        end
    end
    return "jpg"
end

-- Check whether a download directory is configured without triggering an error popup
local function has_download_dir(plugin)
    local dir = plugin and plugin.settings and plugin.settings.download_dir
    if dir and dir ~= "" then return true end
    local home = G_reader_settings and G_reader_settings:readSetting("home_dir")
    return home ~= nil and home ~= ""
end

-- Find an existing local file path for a Komga book without popping up errors
function KomgaSync:getExistingLocalPath(book, series_title)
    if type(book) ~= "table" then return nil end
    local lfs = require("libs/libkoreader-lfs")
    if has_download_dir(self.plugin) and (book.name or book.id) then
        local ok, path = pcall(self.getBookLocalPath, self, book, series_title or book.seriesTitle)
        if ok and type(path) == "string" then
            local existing = resolve_existing_file(path)
            if existing then return existing end
        end
    end
    local cache = self.plugin and self.plugin.settings and self.plugin.settings.matched_books_cache
    if type(cache) == "table" and type(book.id) == "string" then
        for path, id in pairs(cache) do
            if id == book.id and lfs.attributes(path, "mode") == "file" then
                return path
            end
        end
    end
    return nil
end

-- Sync KOReader's local sidecar (.sdr) and BookList cache for a downloaded book
-- when its read status is changed from Komga Browser or Bookshelf.
function KomgaSync:setLocalBookReadStatus(local_path, is_read)
    if type(local_path) ~= "string" or local_path == "" then return end
    local lfs = require("libs/libkoreader-lfs")
    if lfs.attributes(local_path, "mode") ~= "file" then return end

    local function apply_to_doc_settings(ds)
        if not ds then return end
        if is_read then
            local summary = ds:readSetting("summary")
            if type(summary) ~= "table" then summary = {} end
            summary.status = "complete"
            summary.modified = os.date("%Y-%m-%d", os.time())
            ds:saveSetting("summary", summary)
            ds:saveSetting("percent_finished", 1)
        else
            local summary = ds:readSetting("summary")
            if type(summary) == "table" then
                summary.status = nil
                summary.modified = os.date("%Y-%m-%d", os.time())
                ds:saveSetting("summary", summary)
            end
            if ds.delSetting then
                ds:delSetting("percent_finished")
                ds:delSetting("last_page")
                ds:delSetting("last_xpointer")
            else
                ds:saveSetting("percent_finished", nil)
                ds:saveSetting("last_page", nil)
                ds:saveSetting("last_xpointer", nil)
            end
        end
        if ds.flush then ds:flush() end
    end

    pcall(function()
        local applied_live = false
        local ok_rui, ReaderUI = pcall(require, "apps/reader/readerui")
        if ok_rui and ReaderUI and ReaderUI.instance and ReaderUI.instance.document
                and ReaderUI.instance.document.file == local_path
                and ReaderUI.instance.doc_settings then
            apply_to_doc_settings(ReaderUI.instance.doc_settings)
            applied_live = true
        end
        if not applied_live then
            local DocSettings = require("docsettings")
            if is_read or (DocSettings.hasSidecarFile and DocSettings:hasSidecarFile(local_path)) then
                local ds = DocSettings:open(local_path)
                apply_to_doc_settings(ds)
            end
        end
    end)

    pcall(function()
        local BookList = require("ui/widget/booklist")
        if BookList and BookList.setBookInfoCacheProperty then
            BookList.setBookInfoCacheProperty(local_path, "status", is_read and "complete" or nil)
            BookList.setBookInfoCacheProperty(local_path, "percent_finished", is_read and 1 or nil)
        end
    end)
end

-- Mark a single Komga book/chapter as read (is_read = true) or unread (is_read = false).
function KomgaSync:markBookReadStatus(book, is_read, opts)
    opts = opts or {}
    if not self.plugin.api then return false, "Plugin not configured." end
    local book_id = type(book) == "table" and book.id or book
    if type(book_id) ~= "string" or book_id == "" then return false, "Invalid book ID" end

    local _ = self.plugin.i18n._
    local T = self.plugin.i18n.T

    local ok, err
    if is_read then
        ok, err = self.plugin.api:mark_book_read(book_id)
    else
        ok, err = self.plugin.api:mark_book_unread(book_id)
    end

    if not ok then
        logger.err("[Komga Sync] Failed to mark book read status:", tostring(book_id), tostring(err))
        if not opts.quiet then
            self.plugin:notify(T(_("Failed to update read status: %1"), tostring(err or "Unknown error")), "error")
        end
        return false, err
    end

    local prev_state = nil
    if type(book) == "table" then
        if type(book.readProgress) ~= "table" then
            prev_state = "unread"
        elseif book.readProgress.completed == true then
            prev_state = "finished"
        else
            prev_state = "reading"
        end
    end

    local local_path = opts.local_path or self:getExistingLocalPath(type(book) == "table" and book or { id = book_id })
    if local_path then
        self:setLocalBookReadStatus(local_path, is_read)
    end

    if self.plugin.bookshelf and self.plugin.bookshelf.updateBookReadStatus then
        pcall(self.plugin.bookshelf.updateBookReadStatus, book_id, is_read,
            type(book) == "table" and book or nil, opts.skip_notify, prev_state)
    end

    if type(book) == "table" then
        if is_read then
            local pages = type(book.media) == "table" and tonumber(book.media.pagesCount) or nil
            book.readProgress = {
                page = pages or 1,
                completed = true,
            }
        else
            book.readProgress = nil
        end
    end

    if not opts.quiet then
        self.plugin:notify(is_read and _("Marked as read") or _("Marked as unread"), "info")
    end
    return true
end

-- Bulk mark multiple books/chapters as read or unread.
function KomgaSync:markBooksReadStatus(books, is_read, opts)
    opts = opts or {}
    if type(books) ~= "table" or #books == 0 then return 0, 0 end

    local _ = self.plugin.i18n._
    local T = self.plugin.i18n.T
    local ok_count, fail_count = 0, 0

    for _, book in ipairs(books) do
        local ok = self:markBookReadStatus(book, is_read, { quiet = true, skip_notify = true })
        if ok then
            ok_count = ok_count + 1
        else
            fail_count = fail_count + 1
        end
    end

    if ok_count > 0 and self.plugin.bookshelf and self.plugin.bookshelf.notifyChanged then
        pcall(self.plugin.bookshelf.notifyChanged)
    end

    if not opts.quiet then
        if fail_count > 0 then
            self.plugin:notify(T(_("Failed to update %1 of %2 books"), fail_count, #books), "error")
        elseif ok_count == 1 then
            self.plugin:notify(is_read and _("Marked as read") or _("Marked as unread"), "info")
        elseif ok_count > 1 then
            self.plugin:notify(T(is_read and _("Marked %1 books as read") or _("Marked %1 books as unread"), ok_count), "info")
        end
    end
    return ok_count, fail_count
end

-- Mark an entire Komga series as read (is_read = true) or unread (is_read = false).
function KomgaSync:markSeriesReadStatus(series, is_read, opts)
    opts = opts or {}
    if not self.plugin.api then return false, "Plugin not configured." end
    local series_id = type(series) == "table" and series.id or series
    if type(series_id) ~= "string" or series_id == "" then return false, "Invalid series ID" end

    local _ = self.plugin.i18n._
    local T = self.plugin.i18n.T

    local ok, err
    if is_read then
        ok, err = self.plugin.api:mark_series_read(series_id)
    else
        ok, err = self.plugin.api:mark_series_unread(series_id)
    end

    if not ok then
        logger.err("[Komga Sync] Failed to mark series read status:", tostring(series_id), tostring(err))
        if not opts.quiet then
            self.plugin:notify(T(_("Failed to update read status: %1"), tostring(err or "Unknown error")), "error")
        end
        return false, err
    end

    if type(series) == "table" and type(series.booksCount) == "number" then
        if is_read then
            series.booksReadCount = series.booksCount
            series.booksUnreadCount = 0
            series.booksInProgressCount = 0
        else
            series.booksReadCount = 0
            series.booksUnreadCount = series.booksCount
            series.booksInProgressCount = 0
        end
    end

    -- Collect any known books in this series so their local .sdr files stay in sync
    local seen_ids = {}
    local series_books = {}
    local function add_books(list)
        if type(list) ~= "table" then return end
        for _, b in ipairs(list) do
            if type(b) == "table" and type(b.id) == "string" and not seen_ids[b.id] then
                seen_ids[b.id] = true
                series_books[#series_books + 1] = b
            end
        end
    end

    if type(opts.books) == "table" then
        for _, b in ipairs(opts.books) do
            if type(b) == "table" then
                if is_read then
                    local pages = type(b.media) == "table" and tonumber(b.media.pagesCount) or nil
                    b.readProgress = { page = pages or 1, completed = true }
                else
                    b.readProgress = nil
                end
            end
        end
        add_books(opts.books)
    end
    if self.plugin.book_index and self.plugin.book_index.booksInSeries then
        local ok_idx, indexed = pcall(self.plugin.book_index.booksInSeries, series_id)
        if ok_idx then add_books(indexed) end
    end
    if self.plugin.bookshelf and self.plugin.bookshelf.getCachedSeriesBooks then
        local ok_bs, cached = pcall(self.plugin.bookshelf.getCachedSeriesBooks, series_id)
        if ok_bs then add_books(cached) end
    end

    for _, b in ipairs(series_books) do
        local local_path = self:getExistingLocalPath(b, b.seriesTitle)
        if local_path then
            self:setLocalBookReadStatus(local_path, is_read)
        end
    end

    if self.plugin.bookshelf and self.plugin.bookshelf.updateSeriesReadStatus then
        pcall(self.plugin.bookshelf.updateSeriesReadStatus, series_id, is_read)
    end

    if not opts.quiet then
        self.plugin:notify(is_read and _("Marked series as read") or _("Marked series as unread"), "info")
    end
    return true
end

-- Helper to check if a filename has a valid (non-numeric) file extension
local function has_valid_extension(name)
    local matched_ext = name:match("%.([a-zA-Z0-9]+)$")
    if not matched_ext then return false end
    return not matched_ext:match("^%d+$")
end

-- Cancel Readest's pending per-book sync work before we swap documents.
-- Mirrors ReadestSync:onCloseWidget, but runs *before* the switch so a task
-- scheduled for the outgoing chapter cannot fire against the incoming one.
-- This narrows the window only: it cannot recall an HTTP request already in
-- flight, nor a callback parked in NetworkMgr's rerun-when-online queue. The
-- applyBookConfig guard in main.lua is what actually blocks the damage.
function KomgaSync:cancelReadestPendingSync(ui)
    local readest = ui and ui.readest
    if not readest then return end

    if readest.background_pull_task then
        UIManager:unschedule(readest.background_pull_task)
        readest.background_pull_task = nil
    end
    if readest.delayed_push_task then
        UIManager:unschedule(readest.delayed_push_task)
        readest.delayed_push_task = nil
    end
    readest.pull_pending_offline = nil

    logger.info("KomgaSync: Cancelled pending Readest sync tasks before switching documents")
end

-- Get expected local path for a book
function KomgaSync:getBookLocalPath(book, series_title)
    local filename = book.name or book.id
    local ext = ""
    if book.media and book.media.mediaType then
        local mt = book.media.mediaType
        if mt == "application/zip" or mt == "application/x-zip-compressed" then ext = ".cbz"
        elseif mt == "application/pdf" then ext = ".pdf"
        elseif mt == "application/epub+zip" then ext = ".epub"
        elseif mt == "application/x-rar-compressed" or mt == "application/x-rar" then ext = ".cbr"
        end
    end
    if ext ~= "" then
        if filename:sub(-#ext):lower() ~= ext:lower() then
            filename = filename .. ext
        end
    else
        if not has_valid_extension(filename) then
            filename = filename .. ".cbz"
        end
    end
    filename = filename:gsub('[/%\\%:%*%?%"%<%>%|]', '_')
    local download_dir = self.plugin:getDownloadDir()
    if not download_dir then return nil, nil end
    if self.plugin.settings.download_to_library_subfolder then
        local library_id = type(book) == "table" and book.libraryId or nil
        if (not library_id or library_id == "") and type(book) == "table" and book.id and self.plugin.book_index then
            local indexed = self.plugin.book_index.getBook(book.id)
            library_id = indexed and indexed.libraryId or nil
        end
        local lib_name = library_id and self.plugin.getLibraryName and self.plugin:getLibraryName(library_id) or nil
        if lib_name and lib_name ~= "" then
            local clean_lib = lib_name:gsub('[/%\\%:%*%?%"%<%>%|]', '_')
            if clean_lib ~= "" then
                download_dir = download_dir .. "/" .. clean_lib
            end
        end
    end
    if self.plugin.settings.download_to_subfolder and series_title and book.oneshot ~= true then
        local clean_series = series_title:gsub('[/%\\%:%*%?%"%<%>%|]', '_')
        download_dir = download_dir .. "/" .. clean_series
    end
    return download_dir .. "/" .. filename, filename
end

function KomgaSync:isBookDownloaded(book)
    local local_path = self:getBookLocalPath(book, book.seriesTitle)
    if not local_path then return false end
    return resolve_existing_file(local_path) ~= nil
end

-- Configured target format ("jpeg" or "png") for converting unsupported images,
-- or nil when conversion is disabled.
function KomgaSync:getConvertFormat()
    local setting = self.plugin and self.plugin.settings and self.plugin.settings.convert_unsupported_images
    if setting == "off" or setting == false then
        return nil
    elseif setting == "png" then
        return "png"
    end
    return "jpeg"
end

-- Checks Komga's page list for a comic book to see whether any page uses an image
-- format KOReader cannot render (such as AVIF, JXL, or HEIF/HEIC).
-- Returns: needs_convert (bool), pages (table|nil), target_format (string|nil), unsupported_count (number|nil)
function KomgaSync:inspectBookConversion(book)
    local target_format = self:getConvertFormat()
    if not target_format then
        return false
    end
    if not is_convertible_comic_book(book) then
        return false
    end
    local pages, err = self.plugin.api:get_book_pages(book.id)
    if type(pages) ~= "table" or #pages == 0 then
        if err then
            logger.dbg("KomgaSync: Could not inspect book pages for conversion (falling back to raw download):", tostring(err))
        end
        return false
    end
    local unsupported_count = 0
    for _, page in ipairs(pages) do
        if type(page) == "table" and is_unsupported_page_media_type(page.mediaType) then
            unsupported_count = unsupported_count + 1
        end
    end
    if unsupported_count == 0 then
        return false
    end
    logger.info(string.format(
        "KomgaSync: Book %s has %d/%d unsupported page(s) (e.g. AVIF); will convert to %s",
        tostring(book.id), unsupported_count, #pages, target_format))
    return true, pages, target_format, unsupported_count
end

-- Downloads each page from Komga (converting unsupported pages server-side via
-- ?convert=jpeg|png) and repacks them into an uncompressed (STORE) CBZ archive.
function KomgaSync:downloadConvertedBook(book_id, pages, target_format, dest_filepath)
    if type(pages) ~= "table" or #pages == 0 then
        return nil, "No pages to download"
    end
    local ok_archiver, Archiver = pcall(require, "ffi/archiver")
    if not ok_archiver or type(Archiver) ~= "table" or not Archiver.Writer then
        return nil, "Archive writer (ffi/archiver) is unavailable in this KOReader version"
    end

    local ordered = {}
    for idx, page in ipairs(pages) do
        ordered[idx] = { page = page, number = tonumber(page.number) or idx, idx = idx }
    end
    table.sort(ordered, function(a, b)
        if a.number ~= b.number then return a.number < b.number end
        return a.idx < b.idx
    end)

    local cbz = Archiver.Writer:new()
    if not cbz:open(dest_filepath, "zip") then
        local open_err = cbz.err or "Failed to open archive for writing"
        os.remove(dest_filepath)
        return nil, open_err
    end
    -- Pages are already compressed images; STORE avoids slow deflate on e-ink CPUs.
    cbz:setZipCompression("store")

    local digits = math.max(4, #tostring(#ordered))
    local mtime = os.time()

    for idx, entry in ipairs(ordered) do
        local page = entry.page
        local page_num = entry.number
        local page_convert = is_unsupported_page_media_type(page.mediaType) and target_format or nil

        local img_bytes, dl_err, content_type = self.plugin.api:download_book_page(book_id, page_num, page_convert)
        if not img_bytes then
            pcall(cbz.close, cbz)
            os.remove(dest_filepath)
            return nil, dl_err or ("Failed to download page " .. tostring(page_num))
        end

        local ext = extension_for_page(page, page_convert, content_type)
        local entry_name = string.format("%0" .. digits .. "d.%s", idx, ext)
        if not cbz:addFileFromMemory(entry_name, img_bytes, mtime) then
            local write_err = cbz.err or ("Failed to write page " .. tostring(page_num) .. " to CBZ")
            pcall(cbz.close, cbz)
            os.remove(dest_filepath)
            return nil, write_err
        end
    end

    cbz:close()
    return true
end

-- Download book. "Saved" is shown only when no on_success_callback takes over
-- from here (one that opens the book says enough by opening it). quiet leaves
-- out the start and success notices, for a bulk download that shows its own;
-- a failure is always shown. When image conversion (e.g. AVIF -> JPEG/PNG) is
-- required, a foreground notice is always shown so the user expects the longer
-- download time.
function KomgaSync:downloadBook(book, series_title, on_success_callback, on_failure_callback, quiet)
    if not self.plugin.api then return end
    
    local local_path, filename = self:getBookLocalPath(book, series_title)
    if not local_path then
        logger.err("KomgaSync: No download directory available, bailing out of downloadBook")
        if on_failure_callback then
            on_failure_callback("No download directory")
        end
        return
    end
    
    local _ = self.plugin.i18n._
    local T = self.plugin.i18n.T

    -- Check if there is an active background process pre-downloading
    local is_bg_downloading = false
    local bg_proc = nil
    if self.bg_processes and #self.bg_processes > 0 then
        bg_proc = self.bg_processes[1]
        is_bg_downloading = true
    end

    local UIManager = require("ui/uimanager")
    local InfoMessage = require("ui/widget/infomessage")

    if is_bg_downloading and bg_proc then
        logger.info("KomgaSync: Next book is already downloading in background (PID: " .. tostring(bg_proc.pid) .. "). Polling it.")
        local bg_msg = nil
        if not quiet then
            bg_msg = InfoMessage:new{
                text = "[Komga] " .. T(_("Finishing background download of %1..."), filename),
                dismissable = false,
            }
            UIManager:show(bg_msg)
            UIManager:forceRePaint()
        end

        local function close_bg_msg()
            if bg_msg then
                UIManager:close(bg_msg)
                bg_msg = nil
            end
        end

        local function check_ready()
            local existing_path = resolve_existing_file(local_path)
            if existing_path then
                close_bg_msg()
                logger.info("KomgaSync: Background download completed successfully. Opening: " .. existing_path)
                if on_success_callback then
                    UIManager:nextTick(function()
                        on_success_callback(existing_path)
                    end)
                end
            else
                -- Check if the process is still in our active list
                local still_active = false
                for _, proc in ipairs(self.bg_processes) do
                    if proc.pid == bg_proc.pid then
                        still_active = true
                        break
                    end
                end
                
                if not still_active then
                    close_bg_msg()
                    logger.err("KomgaSync: Background download subprocess failed or was cancelled.")
                    if on_failure_callback then
                        UIManager:nextTick(function()
                            on_failure_callback("Background download failed")
                        end)
                    end
                else
                    -- Still running, check again in 1 second
                    UIManager:scheduleIn(1, check_ready)
                end
            end
        end
        UIManager:scheduleIn(1, check_ready)
        return
    end
    
    local util = require("util")
    local final_dir = local_path:match("(.*)/[^/]+")
    util.makePath(final_dir .. "/")
    
    local dl_msg = nil
    if not quiet then
        dl_msg = InfoMessage:new{
            text = "[Komga] " .. T(_("Downloading %1..."), filename),
            dismissable = false,
        }
        UIManager:show(dl_msg)
        UIManager:forceRePaint()
    end
    logger.info("KomgaSync: Starting download of book", book.id, "to", local_path)
    
    local tmp_path = local_path .. ".part"

    local function finish_download(success, err, active_msg)
        if success then
            logger.info("KomgaSync: Download successful for", local_path)
            self.plugin.settings.matched_books_cache[local_path] = book.id
            self.plugin:saveSettings()
            
            pcall(save_book_metadata, self.plugin, local_path, book, series_title)
            if self.plugin.book_index then pcall(self.plugin.book_index.recordBook, book) end

            -- Move file into place after sidecar metadata is fully written
            local os = require("os")
            os.rename(tmp_path, local_path)
            
            -- Download series cover if missing and downloading to a subdir
            self:downloadSeriesCoverIfMissing(book, final_dir, series_title)

            if active_msg then
                UIManager:close(active_msg)
            end

            if not (quiet or on_success_callback) then
                self.plugin:notify(T(_("Saved: %1"), filename), "info")
            end
            
            if on_success_callback then
                UIManager:nextTick(function()
                    on_success_callback(local_path)
                end)
            end
            
            -- Tell FileBrowser to refresh directory and reload file items
            UIManager:nextTick(function()
                pcall(function()
                    local BookInfoManager = require("plugins/coverbrowser.koplugin/bookinfomanager")
                    if BookInfoManager and BookInfoManager.deleteBookInfo then
                        BookInfoManager:deleteBookInfo(local_path)
                    end
                end)
                local ok, FileManager = pcall(require, "apps/filemanager/filemanager")
                if ok and FileManager.instance then
                    if FileManager.instance.file_chooser and FileManager.instance.file_chooser.resetBookInfoCache then
                        pcall(function() FileManager.instance.file_chooser.resetBookInfoCache(local_path) end)
                    end
                    FileManager.instance:onRefresh()
                end
            end)
        else
            if active_msg then
                UIManager:close(active_msg)
            end
            logger.err("KomgaSync: Download failed", tostring(err))
            self.plugin:notify(T(_("Failed: %1"), tostring(err)), "error")
            if on_failure_callback then
                UIManager:nextTick(function()
                    on_failure_callback(tostring(err))
                end)
            end
        end
    end
    
    UIManager:nextTick(function()
        local needs_convert, pages, target_format = self:inspectBookConversion(book)

        if needs_convert then
            local_path, filename = to_cbz_path(local_path, filename)
            tmp_path = local_path .. ".part"
            if dl_msg then
                UIManager:close(dl_msg)
                dl_msg = nil
            end
            local convert_msg = InfoMessage:new{
                text = "[Komga] " .. T(
                    _("Converting %1 (%2 pages to %3)...\nThis may take longer than usual."),
                    filename,
                    #pages,
                    target_format:upper()
                ),
                dismissable = false,
            }
            UIManager:show(convert_msg)
            UIManager:forceRePaint()

            -- Start the blocking page conversion on the next UI tick so the
            -- conversion notice is fully painted and composited before I/O begins.
            UIManager:nextTick(function()
                UIManager:preventStandby()
                local ok_call, dl_ok, dl_err = pcall(self.downloadConvertedBook, self, book.id, pages, target_format, tmp_path)
                UIManager:allowStandby()

                local success, err
                if ok_call then
                    success, err = dl_ok, dl_err
                else
                    os.remove(tmp_path)
                    success, err = nil, tostring(dl_ok)
                end
                finish_download(success, err, convert_msg)
            end)
        else
            local success, err = self.plugin.api:download_book(book.id, tmp_path)
            local active_msg = dl_msg
            dl_msg = nil
            finish_download(success, err, active_msg)
        end
    end)
end

-- Downloads books one after another: one notice when it starts, and the
-- caller's on_done_callback (its "finished" notice) at the end. The books
-- themselves are downloaded quietly; a failure still shows.
function KomgaSync:downloadBooksSeq(books, index, on_done_callback)
    index = index or 1
    if index > #books then
        if on_done_callback then
            on_done_callback()
        end
        return
    end
    if index == 1 then
        local _ = self.plugin.i18n._
        local T = self.plugin.i18n.T
        self.plugin:notify(T(_("Downloading %1 books..."), #books), "info")
    end

    local book = books[index]
    local next_step = function()
        self:downloadBooksSeq(books, index + 1, on_done_callback)
    end

    self:downloadBook(book, book.seriesTitle, next_step, next_step, true)
end

-- Deletes a chapter file the way KOReader's file browser does, except that the
-- sidecar (.sdr: reading position, highlights, notes) is kept.
local function deleteBookFile(path)
    if not os.remove(path) then return false end
    pcall(function() require("ui/widget/booklist").resetBookInfoCache(path) end)
    pcall(function() require("readhistory"):fileDeleted(path) end)
    pcall(function() require("readcollection"):removeItem(path) end)
    return true
end

-- Finished on Komga, or marked finished in KOReader.
function KomgaSync:isChapterFinished(book, path)
    local progress = type(book.readProgress) == "table" and book.readProgress or nil
    if progress and progress.completed == true then return true end
    local DocSettings = require("docsettings")
    if DocSettings:hasSidecarFile(path) then
        local ok, doc_settings = pcall(DocSettings.open, DocSettings, path)
        local summary = ok and doc_settings and doc_settings:readSetting("summary")
        if type(summary) == "table" and summary.status == "complete" then return true end
    end
    return false
end

-- With "keep the last K chapters" set, deletes finished chapters of the series
-- that fall outside the last K -- the chapter just opened counts as one. With
-- K = 3, moving from 4 to 5 keeps 3, 4 and 5 and deletes 2 and earlier.
-- Chapters are ordered by Komga's series order when online (which also covers
-- books downloaded before the book index existed), by the book index offline.
-- Only chapters at the path kokomga downloads to are touched.
function KomgaSync:cleanupOlderChapters(current, keep)
    local md = type(current.metadata) == "table" and current.metadata or {}
    local series_id = type(current.seriesId) == "string" and current.seriesId or nil
    local position = type(md.numberSort) == "number" and md.numberSort or nil
    if not (series_id and position) then return end

    local index = self.plugin.book_index
    local books
    local NetworkMgr = require("ui/network/manager")
    if self.plugin.api and NetworkMgr:isOnline() then
        local response = self.plugin.api:get_books_for_series(series_id,
            { sort = "metadata.numberSort,asc" }, 0, 2000)
        if type(response) == "table" and type(response.content) == "table" then
            books = response.content
            if index then pcall(index.recordBooks, books) end
        end
    end
    if not books and index then books = index.booksInSeries(series_id) end
    if not books then return end

    -- Chapters before the one just opened, nearest first.
    local earlier = {}
    for _, book in ipairs(books) do
        local book_md = type(book.metadata) == "table" and book.metadata or {}
        local n = type(book_md.numberSort) == "number" and book_md.numberSort or nil
        if n and n < position and type(book.id) == "string" and book.id ~= current.id then
            earlier[#earlier + 1] = { book = book, n = n }
        end
    end
    table.sort(earlier, function(a, b) return a.n > b.n end)

    -- Silent: this runs while the next chapter is being read.
    -- earlier[1 .. keep-1] stay; everything from earlier[keep] on may go.
    for i = keep, #earlier do
        local book = earlier[i].book
        local series_title = type(book.seriesTitle) == "string" and book.seriesTitle or nil
        local ok, path = pcall(self.getBookLocalPath, self, book, series_title)
        local existing = ok and resolve_existing_file(path) or nil
        if existing and self:isChapterFinished(book, existing) and deleteBookFile(existing) then
            logger.info("KomgaSync: Removed finished chapter:", existing)
        end
    end
end

-- Runs the cleanup shortly after the next chapter opens, once the chapter just
-- left is closed and its progress has been pushed.
function KomgaSync:scheduleChapterCleanup(current)
    local keep = tonumber(self.plugin.settings.keep_recent_chapters) or 0
    if keep <= 0 or type(current) ~= "table" then return end
    local UIManager = require("ui/uimanager")
    UIManager:scheduleIn(2, function()
        local ok, err = pcall(self.cleanupOlderChapters, self, current, math.floor(keep))
        if not ok then logger.warn("KomgaSync: chapter cleanup failed:", tostring(err)) end
    end)
end

-- The book after book_id, and where the answer came from: "index" when the
-- book index already knows it (works offline, and saves a round trip online),
-- "network" when the server was asked, "none" when there is no next book, or
-- "offline" when nothing is known and the server can't be reached.
function KomgaSync:resolveNextBook(book_id)
    local index = self.plugin.book_index
    local known = index and index.getNext(book_id)
    if known then return known, "index" end

    local NetworkMgr = require("ui/network/manager")
    if not NetworkMgr:isOnline() then
        return nil, known == false and "none" or "offline"
    end

    -- A 404 means the book is the last in its series. Any other failure says
    -- nothing about the series, so it is not recorded.
    local next_book, err = self.plugin.api:get_next_book(book_id)
    if index and (next_book or tostring(err or ""):find("404", 1, true)) then
        pcall(index.recordNext, book_id, next_book)
    end
    return next_book, next_book and "network" or "none"
end

-- Learns what follows the book at filepath while it is being read, so the
-- end-of-book flow can open the next chapter without the server. Asks only for
-- what the index lacks; a book last seen as the end of its series is checked
-- again, since a new chapter may have been added since.
function KomgaSync:rememberNextBook(filepath)
    local index = self.plugin.book_index
    if not (index and self.plugin.api and filepath) then return end
    local book_id = self:getOrMatchBook(filepath)
    if not book_id then return end
    if index.getBook(book_id) and index.getNext(book_id) then return end

    local NetworkMgr = require("ui/network/manager")
    if not NetworkMgr:isOnline() then return end

    if not index.getBook(book_id) then
        local book = self.plugin.api:get_book(book_id)
        if type(book) == "table" then pcall(index.recordBook, book) end
    end
    if not index.getNext(book_id) then
        self:resolveNextBook(book_id)
    end
end

function KomgaSync:promptNextChapter(ui, show_native_func)
    if not self.plugin.api or not ui or not ui.document then return end
    local filepath = ui.document.file
    if not filepath then return end

    local book_id = self.plugin.settings.matched_books_cache[filepath]
    if not book_id then return end

    local _ = self.plugin.i18n._
    local T = self.plugin.i18n.T

    -- Respect KOReader's "Always mark as finished" setting
    logger.info("KomgaSync: Checking auto mark. G_reader_settings exists:", G_reader_settings ~= nil)
    if G_reader_settings then
        local is_auto = G_reader_settings:isTrue("end_document_auto_mark")
        logger.info("KomgaSync: end_document_auto_mark value:", is_auto)
        if is_auto then
            if ui.doc_settings then
                local summary = ui.doc_settings:readSetting("summary")
                if type(summary) == "table" then
                    summary.status = "complete"
                    summary.modified = os.date("%Y-%m-%d", os.time())
                    ui.doc_settings:saveSetting("summary", summary)
                    logger.info("KomgaSync: Marked summary.status as complete.")
                end
            end
            pcall(function()
                local BookList = require("ui/widget/booklist")
                BookList.setBookInfoCacheProperty(filepath, "status", "complete")
                logger.info("KomgaSync: Updated BookList cache.")
            end)
            -- Also push the 100% progress up to the Komga server
            self:pushProgressForDocument(ui, true)
        end
    end

    local UIManager = require("ui/uimanager")
    local ButtonDialog = require("ui/widget/buttondialog")

    -- From the book index when known, so a downloaded next chapter opens even
    -- offline; otherwise from the server.
    local next_book, next_source = self:resolveNextBook(book_id)

    if not next_book and next_source == "offline" then
        local dialog
        dialog = ButtonDialog:new{
            title = _("No Wi-Fi connection. Cannot check for the next chapter."),
            buttons = {
                {
                    {
                        text = _("Open Next Chapter"),
                        enabled = false,
                        callback = function() end
                    }
                },
                {
                    {
                        text = _("Default Action"),
                        callback = function()
                            UIManager:close(dialog)
                            if show_native_func then
                                show_native_func()
                            end
                        end
                    },
                    {
                        text = _("Cancel"),
                        callback = function()
                            UIManager:close(dialog)
                        end
                    }
                }
            }
        }
        UIManager:show(dialog)
        return true
    end

    if not next_book then
        logger.info("KomgaSync: No next chapter found.")
        self.plugin:notify(_("No next chapter found."), "info")
        return false
    end

    local series_title = next_book.seriesTitle
    local local_path, filename = self:getBookLocalPath(next_book, series_title)
    if not local_path then return false end

    local existing_path = resolve_existing_file(local_path)
    local is_downloaded = (existing_path ~= nil)
    if existing_path then
        local_path = existing_path
    end

    local UIManager = require("ui/uimanager")

    if self.plugin.settings.skip_end_of_book_prompt and is_downloaded then
        logger.info("KomgaSync: skip_end_of_book_prompt is enabled, opening next book directly: " .. tostring(local_path))
        UIManager:nextTick(function()
            local filemanagerutil = require("apps/filemanager/filemanagerutil")
            self:cancelReadestPendingSync(ui)
            filemanagerutil.openFile(ui, local_path)
            self:scheduleChapterCleanup(next_book)
        end)
        return true
    end

    local Event = require("ui/event")
    
    local title = next_book.metadata and next_book.metadata.title or next_book.name or "Untitled"
    local prompt_msg = is_downloaded and 
        T(_("Next chapter is ready: %1"), title) or 
        T(_("Next chapter is not downloaded: %1"), title)

    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    dialog = ButtonDialog:new{
        title = prompt_msg,
        buttons = {
            {
                {
                    text = is_downloaded and _("Open Next Chapter") or _("Download & Open"),
                    is_enter_default = true,
                    callback = function()
                        UIManager:close(dialog)
                        local function open_doc(path)
                            logger.info("KomgaSync: Opening next chapter:", path)
                            UIManager:nextTick(function()
                                local filemanagerutil = require("apps/filemanager/filemanagerutil")
                                self:cancelReadestPendingSync(ui)
                                filemanagerutil.openFile(ui, path)
                                self:scheduleChapterCleanup(next_book)
                            end)
                        end

                        if is_downloaded then
                            open_doc(local_path)
                        elseif next_book._trimmed then
                            -- Known from the book index, which keeps only what
                            -- locating the file needs: fetch the full book so the
                            -- download writes its complete metadata.
                            local full = self.plugin.api:get_book(next_book.id)
                            if type(full) == "table" and type(full.id) == "string" then
                                local full_series = type(full.seriesTitle) == "string" and full.seriesTitle or nil
                                self:downloadBook(full, full_series, open_doc)
                            else
                                self.plugin:notify(_("Couldn't load this book from Komga."), "error")
                            end
                        else
                            self:downloadBook(next_book, series_title, open_doc)
                        end
                    end
                }
            },
            {
                {
                    text = _("Default Action"),
                    callback = function()
                        UIManager:close(dialog)
                        if show_native_func then
                            show_native_func()
                        end
                    end
                },
                {
                    text = _("Cancel"),
                    callback = function()
                        UIManager:close(dialog)
                    end
                }
            }
        }
    }
    UIManager:show(dialog)
    
    return true
end

function KomgaSync:downloadSeriesCoverIfMissing(book, final_dir, series_title)
    if not self.plugin.api then return end
    
    -- Check if we are downloading to a subdir of the series
    local is_subdir = self.plugin.settings.download_to_subfolder and series_title and series_title ~= "" and book.oneshot ~= true
    if not is_subdir then
        return
    end

    local lfs = require("libs/libkoreader-lfs")
    
    -- Check if final_dir is a valid directory
    local mode = lfs.attributes(final_dir, "mode")
    if mode ~= "directory" then
        return
    end

    -- Check if .cover* already exists in final_dir
    local has_cover = false
    for file in lfs.dir(final_dir) do
        if file:match("^%.cover%.") or file:match("^%.cover$") then
            has_cover = true
            break
        end
    end

    if has_cover then
        logger.info("KomgaSync: Series cover already exists in directory", final_dir)
        return
    end

    -- Download the series cover if seriesId is available
    local series_id = book.seriesId
    if not series_id then
        logger.warn("KomgaSync: Cannot download series cover, book.seriesId is missing")
        return
    end

    logger.info("KomgaSync: Downloading series cover for series", series_id, "to", final_dir)
    local img_data, err = self.plugin.api:download_series_thumbnail(series_id)
    if not img_data or type(img_data) ~= "string" or #img_data == 0 then
        logger.err("KomgaSync: Failed to download series cover:", tostring(err))
        return
    end

    -- Detect image format
    local ext = "jpg"
    if img_data:sub(1, 4) == "\137PNG" or img_data:sub(1, 4) == "\137\080\078\071" then
        ext = "png"
    elseif img_data:sub(1, 3) == "\255\216\255" or img_data:sub(1, 2) == "\255\216" then
        ext = "jpg"
    elseif img_data:sub(1, 4) == "RIFF" and img_data:sub(9, 12) == "WEBP" then
        ext = "webp"
    elseif img_data:sub(1, 3) == "GIF" then
        ext = "gif"
    end

    local cover_filename = ".cover." .. ext
    local cover_filepath = final_dir .. "/" .. cover_filename

    -- Write the cover image file
    local f, f_err = io.open(cover_filepath, "wb")
    if f then
        f:write(img_data)
        f:close()
        logger.info("KomgaSync: Successfully saved series cover to", cover_filepath)
    else
        logger.err("KomgaSync: Failed to write series cover file:", tostring(f_err))
    end
end

function KomgaSync:preDownloadNextBook(filepath)
    local download_count = self.plugin.settings.auto_download_next or 0
    if download_count <= 0 then
        logger.info("KomgaSync: auto_download_next is disabled, skipping pre-download")
        return
    end

    local NetworkMgr = require("ui/network/manager")
    if not NetworkMgr:isOnline() then
        logger.info("KomgaSync: Offline, skipping background pre-download check")
        return
    end

    local book_id = self:getOrMatchBook(filepath)
    if not book_id then
        logger.warn("KomgaSync: Current book not matched, cannot pre-download next book")
        return
    end

    -- Limit to 1 background pre-download subprocess at a time
    if not self.bg_processes then
        self.bg_processes = {}
    end
    if #self.bg_processes > 0 then
        logger.info("KomgaSync: A background pre-download is already active. Skipping new spawn.")
        return
    end

    local ffiutil = require("ffi/util")
    local UIManager = require("ui/uimanager")
    local os = require("os")

    -- Call runInSubProcess with_pipe = true
    local pid, parent_read_fd = ffiutil.runInSubProcess(function(pid, child_write_fd)
        local success, result = pcall(function()
            local current_id = book_id
            local downloaded_books = {}
            local already_downloaded_count = 0
            local errors = {}
            -- Each "this book is followed by that one" found along the way,
            -- handed back so the parent can record it in the book index (the
            -- index is only ever written by the parent).
            local links = {}
            local book_index = self.plugin.book_index

            for step = 1, download_count do
                local next_book = self.plugin.api:get_next_book(current_id)
                if next_book and book_index then
                    links[#links + 1] = { from = current_id, next = book_index.trim(next_book) }
                end
                if not next_book then
                    logger.info("KomgaSync bg: No next chapter found after book ID " .. tostring(current_id))
                    break
                end

                local series_title = next_book.seriesTitle
                local local_path, filename = self:getBookLocalPath(next_book, series_title)
                if not local_path then
                    table.insert(errors, "No download path available for " .. tostring(next_book.name))
                    break
                end

                if resolve_existing_file(local_path) then
                    already_downloaded_count = already_downloaded_count + 1
                    current_id = next_book.id
                else
                    -- Start downloading (silently converting unsupported pages such as AVIF if needed)
                    local util = require("util")
                    local final_dir = local_path:match("(.*)/[^/]+")
                    util.makePath(final_dir .. "/")

                    local needs_convert, pages, target_format = self:inspectBookConversion(next_book)
                    local tmp_path, dl_success, dl_err
                    if needs_convert then
                        local_path, filename = to_cbz_path(local_path, filename)
                        tmp_path = local_path .. ".part"
                        logger.info("KomgaSync bg: Converting book " .. next_book.id .. " (" .. tostring(#pages) .. " pages to " .. tostring(target_format) .. ") in background to " .. tmp_path)
                        dl_success, dl_err = self:downloadConvertedBook(next_book.id, pages, target_format, tmp_path)
                    else
                        tmp_path = local_path .. ".part"
                        logger.info("KomgaSync bg: Downloading book " .. next_book.id .. " in background to " .. tmp_path)
                        dl_success, dl_err = self.plugin.api:download_book(next_book.id, tmp_path)
                    end
                    if dl_success then
                        pcall(save_book_metadata, self.plugin, local_path, next_book, series_title)
                        local os = require("os")
                        os.rename(tmp_path, local_path)
                        self:downloadSeriesCoverIfMissing(next_book, final_dir, series_title)
                        logger.info("KomgaSync bg: Finished downloading next chapter: " .. local_path)
                        table.insert(downloaded_books, {
                            local_path = local_path,
                            next_book_id = next_book.id,
                            filename = filename
                        })
                        current_id = next_book.id
                    else
                        logger.err("KomgaSync bg: Failed to download book " .. next_book.id .. ": " .. tostring(dl_err))
                        table.insert(errors, tostring(dl_err))
                        break -- stop downloading subsequent ones if one fails
                    end
                end
            end

            return {
                status = "success",
                downloaded = downloaded_books,
                already_downloaded = already_downloaded_count,
                links = links,
                errors = errors
            }
        end)

        local JSON = require("json")
        local output_str
        if success then
            output_str = JSON.encode(result)
        else
            output_str = JSON.encode({ status = "error", message = tostring(result) })
        end
        ffiutil.writeToFD(child_write_fd, output_str, true)
    end, true) -- with_pipe = true

    if not pid then
        logger.err("KomgaSync: Failed to fork background pre-download subprocess")
        return
    end

    logger.info("KomgaSync: Spawning background pre-download subprocess. PID: " .. tostring(pid))
    UIManager:preventStandby()

    table.insert(self.bg_processes, {
        pid = pid,
        parent_read_fd = parent_read_fd,
        current_book_id = book_id,
        start_time = os.time()
    })

    if not self.bg_collector_scheduled then
        self.bg_collector_scheduled = true
        UIManager:scheduleIn(1, function()
            self:collectBgDownloads()
        end)
    end
end

function KomgaSync:collectBgDownloads()
    if not self.bg_processes or #self.bg_processes == 0 then
        self.bg_collector_scheduled = false
        return
    end

    local ffiutil = require("ffi/util")
    local UIManager = require("ui/uimanager")
    local os = require("os")

    for i = #self.bg_processes, 1, -1 do
        local proc = self.bg_processes[i]
        if ffiutil.isSubProcessDone(proc.pid) then
            logger.info("KomgaSync: Background pre-download subprocess done. PID: " .. tostring(proc.pid))
            table.remove(self.bg_processes, i)
            UIManager:allowStandby()

            -- Read pipe output
            local ret_str = ""
            if proc.parent_read_fd then
                ret_str = ffiutil.readAllFromFD(proc.parent_read_fd)
            end

            local JSON = require("json")
            local ok, result = pcall(JSON.decode, ret_str)
            if ok and result and type(result) == "table" then
                if result.status == "success" then
                    local book_index = self.plugin.book_index
                    if book_index and type(result.links) == "table" then
                        for _, link in ipairs(result.links) do
                            if type(link) == "table" and type(link.from) == "string" and type(link.next) == "table" then
                                pcall(book_index.recordNext, link.from, link.next)
                            end
                        end
                    end
                    if result.downloaded and #result.downloaded > 0 then
                        for _, item in ipairs(result.downloaded) do
                            -- Update matched_books_cache in the parent process
                            self.plugin.settings.matched_books_cache[item.local_path] = item.next_book_id
                        end
                        self.plugin:saveSettings()

                        -- Log pre-download completion silently
                        if #result.downloaded == 1 then
                            logger.info("KomgaSync: Next chapter downloaded in background: " .. tostring(result.downloaded[1].filename))
                        else
                            logger.info("KomgaSync: Downloaded " .. tostring(#result.downloaded) .. " next chapters in background")
                        end

                        -- Trigger UI refresh if FileManager is open
                        UIManager:nextTick(function()
                            pcall(function()
                                local BookInfoManager = require("plugins/coverbrowser.koplugin/bookinfomanager")
                                if BookInfoManager and BookInfoManager.deleteBookInfo then
                                    for _, item in ipairs(result.downloaded) do
                                        BookInfoManager:deleteBookInfo(item.local_path)
                                    end
                                end
                            end)
                            local ok2, FileManager = pcall(require, "apps/filemanager/filemanager")
                            if ok2 and FileManager.instance then
                                if FileManager.instance.file_chooser and FileManager.instance.file_chooser.resetBookInfoCache then
                                    for _, item in ipairs(result.downloaded) do
                                        pcall(function() FileManager.instance.file_chooser.resetBookInfoCache(item.local_path) end)
                                    end
                                end
                                FileManager.instance:onRefresh()
                            end
                        end)
                    else
                        logger.info("KomgaSync: Background check completed - no new chapters downloaded (already downloaded: " .. tostring(result.already_downloaded) .. ")")
                    end
                elseif result.status == "error" then
                    logger.warn("KomgaSync: Background pre-download failed: " .. tostring(result.message))
                end
            else
                logger.err("KomgaSync: Failed to parse result from background download subprocess. Error: " .. tostring(result) .. " | Raw Input: " .. tostring(ret_str))
            end

            -- Check if the user has switched chapters/books during the download.
            -- If so, trigger a new pre-download window check for the currently active book.
            local current_filepath = self.plugin.ui and self.plugin.ui.document and self.plugin.ui.document.file
            if current_filepath then
                local current_book_id = self:getOrMatchBook(current_filepath)
                if current_book_id and current_book_id ~= proc.current_book_id then
                    logger.info("KomgaSync: User switched book during pre-download. Cascade triggering for new book.")
                    UIManager:nextTick(function()
                        self:preDownloadNextBook(current_filepath)
                    end)
                end
            end
        else
            local elapsed = os.time() - proc.start_time
            if elapsed > 600 then -- 10 minutes
                logger.warn("KomgaSync: Background download subprocess PID: " .. tostring(proc.pid) .. " timed out. Terminating.")
                ffiutil.terminateSubProcess(proc.pid)
            end
        end
    end

    if #self.bg_processes > 0 then
        -- Schedule the next check
        UIManager:scheduleIn(1, function()
            self:collectBgDownloads()
        end)
    else
        self.bg_collector_scheduled = false
    end
end

return KomgaSync
