--[[
    Komga UI Menu Generator
    Builds KOReader standard menu trees for libraries and settings.
--]]

local UIManager = require("ui/uimanager")
local InputDialog = require("ui/widget/inputdialog")
local MultiInputDialog = require("ui/widget/multiinputdialog")
local logger = require("logger")

local KomgaMenu = {}

function KomgaMenu:new(plugin)
    local o = { plugin = plugin }
    return setmetatable(o, { __index = self })
end

function KomgaMenu:showBrowser()
    local NetworkMgr = require("ui/network/manager")
    NetworkMgr:runWhenOnline(function()
        if not self.plugin.settings.server_url or self.plugin.settings.server_url == "" or
           not self.plugin.settings.api_key or self.plugin.settings.api_key == "" then
            self:promptSetup(function()
                local KomgaBrowser = require("ui/browser")
                local browser = KomgaBrowser:new{ plugin = self.plugin }
                UIManager:show(browser)
            end)
        else
            local KomgaBrowser = require("ui/browser")
            local browser = KomgaBrowser:new{ plugin = self.plugin }
            UIManager:show(browser)
        end
    end)
end


-- Plugin settings sub-menu
function KomgaMenu:createSettingsMenu()
    local _ = self.plugin.i18n._
    local T = self.plugin.i18n.T
    local submenu = {}

    table.insert(submenu, {
        text = _("Komga Browser"),
        separator = true,
        callback = function(touchmenu_instance)
            if touchmenu_instance and touchmenu_instance.onCloseAllMenus then
                touchmenu_instance:onCloseAllMenus()
            end
            self:showBrowser()
        end
    })

    if self.plugin.ui and self.plugin.ui.document then
        local filepath = self.plugin.ui.document.file
        local is_linked = false
        if filepath then
            local book_id = self.plugin.sync:getOrMatchBook(filepath)
            if book_id then
                is_linked = true
            end
        end

        if not is_linked then
            table.insert(submenu, {
                text = _("Manual Match Current Book"),
                separator = true,
                callback = function()
                    self.plugin.sync:matchCurrentBook()
                end
            })
        else
            table.insert(submenu, {
                text = _("Unlink Current Book"),
                separator = true,
                callback = function()
                    self.plugin.sync:unlinkCurrentBook()
                end
            })
        end
    end

    table.insert(submenu, {
        text = _("Server Setup"),
        keep_menu_open = true,
        sub_item_table_func = function()
            return {
                {
                    text = _("Server URL"),
                    keep_menu_open = true,
                    callback = function(touchmenu_instance) self:promptInput(_("Server URL"), "server_url", nil, touchmenu_instance) end
                },
                {
                    text = _("API Key"),
                    keep_menu_open = true,
                    callback = function(touchmenu_instance) self:promptInput(_("API Key"), "api_key", nil, touchmenu_instance) end
                },
                {
                    text = _("Auto-Generate API Key"),
                    keep_menu_open = true,
                    callback = function() self:promptAutoGenerate() end
                }
            }
        end
    })

    table.insert(submenu, {
        text = _("Downloads & Storage"),
        keep_menu_open = true,
        sub_item_table_func = function()
            return {
                {
                    text = _("Custom Download Dir"),
                    keep_menu_open = true,
                    callback = function(touchmenu_instance) self:promptInput(_("Custom Download Dir"), "download_dir", nil, touchmenu_instance) end
                },
                {
                    text = _("Separate Libraries into Subfolders"),
                    checked_func = function() return self.plugin.settings.download_to_library_subfolder == true end,
                    keep_menu_open = true,
                    callback = function()
                        self.plugin.settings.download_to_library_subfolder = not self.plugin.settings.download_to_library_subfolder
                        self.plugin:saveSettings()
                    end
                },
                {
                    text = _("Download into Series Subfolders"),
                    checked_func = function() return self.plugin.settings.download_to_subfolder end,
                    keep_menu_open = true,
                    separator = true,
                    callback = function()
                        self.plugin.settings.download_to_subfolder = not self.plugin.settings.download_to_subfolder
                        self.plugin:saveSettings()
                    end
                },
                {
                    text_func = function()
                        local count = self.plugin.settings.auto_download_next or 0
                        if count == 0 then
                            return _("Pre-download next chapters: Disabled")
                        elseif count == 1 then
                            return _("Pre-download next chapters: 1 chapter")
                        else
                            return T(_("Pre-download next chapters: %1 chapters"), count)
                        end
                    end,
                    keep_menu_open = true,
                    callback = function(touchmenu_instance)
                        self:promptInput(_("Pre-download next chapters (0 to disable)"), "auto_download_next", true, touchmenu_instance)
                    end
                },
                {
                    text_func = function()
                        local keep = tonumber(self.plugin.settings.keep_recent_chapters) or 0
                        if keep <= 0 then
                            return _("Remove finished chapters: Off")
                        end
                        return T(_("Remove finished chapters: keep last %1"), keep)
                    end,
                    keep_menu_open = true,
                    separator = true,
                    callback = function(touchmenu_instance)
                        self:promptInput(_("Keep the last N chapters (0 to keep all)"), "keep_recent_chapters", true, touchmenu_instance)
                    end
                },
                {
                    text_func = function()
                        local fmt = self.plugin.settings.convert_unsupported_images
                        if fmt == "off" or fmt == false then
                            return _("Convert unsupported images (AVIF): Off")
                        elseif fmt == "png" then
                            return _("Convert unsupported images (AVIF): PNG")
                        end
                        return _("Convert unsupported images (AVIF): JPEG")
                    end,
                    keep_menu_open = true,
                    callback = function(touchmenu_instance)
                        local cur = self.plugin.settings.convert_unsupported_images
                        if cur == "png" then
                            self.plugin.settings.convert_unsupported_images = "off"
                        elseif cur == "off" or cur == false then
                            self.plugin.settings.convert_unsupported_images = "jpeg"
                        else
                            self.plugin.settings.convert_unsupported_images = "png"
                        end
                        self.plugin:saveSettings()
                        if touchmenu_instance and touchmenu_instance.updateItems then
                            touchmenu_instance:updateItems()
                        end
                    end
                }
            }
        end
    })

    table.insert(submenu, {
        text = _("Sync & Reading"),
        keep_menu_open = true,
        sub_item_table_func = function()
            return {
                {
                    text = _("Use Komga server progress when available"),
                    checked_func = function() return self.plugin.settings.use_komga_sync end,
                    keep_menu_open = true,
                    callback = function()
                        self.plugin.settings.use_komga_sync = not self.plugin.settings.use_komga_sync
                        self.plugin:saveSettings()
                    end
                },
                {
                    text = _("Disable Readest sync for Komga books"),
                    checked_func = function() return self.plugin.settings.disable_readest_sync_for_komga end,
                    keep_menu_open = true,
                    separator = true,
                    callback = function()
                        self.plugin.settings.disable_readest_sync_for_komga = not self.plugin.settings.disable_readest_sync_for_komga
                        self.plugin:saveSettings()
                    end
                },
                {
                    text = _("Auto RTL for Komga books"),
                    checked_func = function() return self.plugin.settings.auto_rtl_direction end,
                    keep_menu_open = true,
                    callback = function()
                        self.plugin.settings.auto_rtl_direction = not self.plugin.settings.auto_rtl_direction
                        self.plugin:saveSettings()
                    end
                },
                {
                    text = _("Skip end-of-book prompt (directly open next book)"),
                    checked_func = function() return self.plugin.settings.skip_end_of_book_prompt end,
                    keep_menu_open = true,
                    callback = function()
                        self.plugin.settings.skip_end_of_book_prompt = not self.plugin.settings.skip_end_of_book_prompt
                        self.plugin:saveSettings()
                    end
                }
            }
        end
    })

    table.insert(submenu, {
        text = _("Display & Appearance"),
        keep_menu_open = true,
        sub_item_table_func = function()
            return {
                {
                    text_func = function()
                        return self.plugin.settings.view_mode == "grid" and _("Default View Mode: Grid") or _("Default View Mode: List")
                    end,
                    keep_menu_open = true,
                    separator = true,
                    callback = function(touchmenu_instance)
                        self.plugin.settings.view_mode = self.plugin.settings.view_mode == "grid" and "list" or "grid"
                        self.plugin:saveSettings()
                        if touchmenu_instance and touchmenu_instance.updateItems then
                            touchmenu_instance:updateItems()
                        end
                    end
                },
                {
                    text_func = function() return T(_("List Mode Rows (%1)"), self.plugin.settings.list_rows or 5) end,
                    keep_menu_open = true,
                    callback = function(touchmenu_instance) self:promptInput(_("List Rows"), "list_rows", true, touchmenu_instance) end
                },
                {
                    text_func = function() return T(_("Grid Mode Columns (%1)"), self.plugin.settings.grid_columns or 3) end,
                    keep_menu_open = true,
                    callback = function(touchmenu_instance) self:promptInput(_("Grid Columns"), "grid_columns", true, touchmenu_instance) end
                },
                {
                    text_func = function() return T(_("Grid Mode Rows (%1)"), self.plugin.settings.grid_rows or 3) end,
                    keep_menu_open = true,
                    separator = true,
                    callback = function(touchmenu_instance) self:promptInput(_("Grid Rows"), "grid_rows", true, touchmenu_instance) end
                },
                {
                    text = _("Only list writers as authors"),
                    checked_func = function() return self.plugin.settings.writers_only_authors end,
                    keep_menu_open = true,
                    callback = function()
                        self.plugin.settings.writers_only_authors = not self.plugin.settings.writers_only_authors
                        self.plugin:saveSettings()
                    end
                }
            }
        end
    })

    table.insert(submenu, {
        text = _("Cache"),
        keep_menu_open = true,
        sub_item_table_func = function()
            return {
                {
                    text = _("Never update cached covers"),
                    checked_func = function() return self.plugin.settings.never_update_covers end,
                    keep_menu_open = true,
                    callback = function()
                        self.plugin.settings.never_update_covers = not self.plugin.settings.never_update_covers
                        self.plugin:saveSettings()
                    end
                },
                {
                    text = _("Clean Cache"),
                    keep_menu_open = true,
                    callback = function()
                        self.plugin.cache:clear()
                        self.plugin:notify(_("Cache cleared"), "info")
                    end
                }
            }
        end
    })

    return submenu
end


-- UI prompt helper
function KomgaMenu:promptInput(title, setting_key, is_number, touchmenu_instance)
    local _ = self.plugin.i18n._
    local input
    input = InputDialog:new{
        title = title,
        input = tostring(self.plugin.settings[setting_key] or ""),
        buttons = {
            {
                {
                    text = _("Cancel"),
                    id = "close",
                    callback = function()
                        UIManager:close(input)
                    end,
                },
                {
                    text = _("Save"),
                    callback = function()
                        local value = input:getInputValue()
                        if is_number then
                            value = tonumber(value)
                            if not value then
                                self.plugin:notify(_("Invalid number"), "error")
                                return
                            end
                        end
                        self.plugin.settings[setting_key] = value
                        self.plugin:saveSettings()
                        if setting_key == "server_url" or setting_key == "api_key" then
                            self.plugin:initAPI()
                        end
                        -- No "Updated" notice: the menu shows the new value.
                        if touchmenu_instance and touchmenu_instance.updateItems then
                            touchmenu_instance:updateItems()
                        end
                        UIManager:close(input)
                    end,
                },
            },
        },
    }
    UIManager:show(input)
    input:onShowKeyboard()
end

function KomgaMenu:promptSetup(on_success_callback)
    local _ = self.plugin.i18n._
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    dialog = ButtonDialog:new{
        title = _("Komga is not configured. Please set up connection."),
        buttons = {
            {
                {
                    text = _("Manual Setup"),
                    callback = function()
                        UIManager:close(dialog)
                        self:promptManualSetup(on_success_callback)
                    end
                },
                {
                    text = _("Auto-Generate API Key"),
                    callback = function()
                        UIManager:close(dialog)
                        self:promptAutoGenerate(on_success_callback)
                    end
                }
            },
            {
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
end

function KomgaMenu:promptManualSetup(on_success_callback)
    local _ = self.plugin.i18n._
    local dialog
    dialog = MultiInputDialog:new{
        title = _("Manual Server Setup"),
        fields = {
            {
                text = self.plugin.settings.server_url or "http://",
                hint = _("Server URL"),
            },
            {
                text = self.plugin.settings.api_key or "",
                hint = _("API Key"),
            }
        },
        buttons = {
            {
                {
                    text = _("Cancel"),
                    id = "close",
                    callback = function()
                        UIManager:close(dialog)
                    end
                },
                {
                    text = _("Save"),
                    is_enter_default = true,
                    callback = function()
                        local url, api_key = unpack(dialog:getFields())
                        local util = require("util")
                        url = util.trim(url)
                        api_key = util.trim(api_key)
                        
                        if url == "" then
                            self.plugin:notify(_("Server URL cannot be empty"), "error")
                            return
                        end
                        if api_key == "" then
                            self.plugin:notify(_("API Key cannot be empty"), "error")
                            return
                        end
                        
                        self.plugin.settings.server_url = url
                        self.plugin.settings.api_key = api_key
                        self.plugin:saveSettings()
                        self.plugin:initAPI()
                        
                        UIManager:close(dialog)
                        self.plugin:notify(_("Server connection saved"), "info")
                        if on_success_callback then
                            on_success_callback()
                        end
                    end
                }
            }
        }
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function KomgaMenu:promptAutoGenerate(on_success_callback)
    local _ = self.plugin.i18n._
    local T = self.plugin.i18n.T
    local dialog
    dialog = MultiInputDialog:new{
        title = _("Auto-Generate API Key"),
        fields = {
            {
                text = self.plugin.settings.server_url or "http://",
                hint = _("Server URL"),
            },
            {
                hint = _("Username/Email"),
            },
            {
                hint = _("Password"),
                text_type = "password",
            }
        },
        buttons = {
            {
                {
                    text = _("Cancel"),
                    id = "close",
                    callback = function()
                        UIManager:close(dialog)
                    end
                },
                {
                    text = _("Generate"),
                    is_enter_default = true,
                    callback = function()
                        local url, username, password = unpack(dialog:getFields())
                        local util = require("util")
                        url = util.trim(url)
                        username = util.trim(username)
                        
                        if url == "" then
                            self.plugin:notify(_("Server URL cannot be empty"), "error")
                            return
                        end
                        if username == "" or password == "" then
                            self.plugin:notify(_("Username and Password are required"), "error")
                            return
                        end
                        
                        UIManager:close(dialog)
                        
                        local NetworkMgr = require("ui/network/manager")
                        NetworkMgr:runWhenOnline(function()
                            UIManager:show(require("ui/widget/infomessage"):new{
                                text = _("Generating API Key. Please wait..."),
                                timeout = 2
                            })
                            
                            UIManager:scheduleIn(0.5, function()
                                local KomgaAPI = require(self.plugin.plugin_dir .. "core/api")
                                local api = KomgaAPI:new(url, "")
                                api:set_basic_auth(username, password)
                                
                                local Device = require("device")
                                local key_comment = "KOReader kokomga (" .. (Device.model or "Unknown Device") .. ")"
                                
                                local result, err = api:generate_api_key(key_comment)
                                if result and type(result) == "table" and result.key then
                                    self.plugin.settings.server_url = url
                                    self.plugin.settings.api_key = result.key
                                    self.plugin:saveSettings()
                                    self.plugin:initAPI()
                                    self.plugin:notify(_("API Key generated successfully!"), "info")
                                    if on_success_callback then
                                        on_success_callback()
                                    end
                                else
                                    self.plugin:notify(T(_("Generation failed: %1"), err or "Unknown error"), "error")
                                end
                            end)
                        end)
                    end
                }
            }
        }
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

return KomgaMenu
