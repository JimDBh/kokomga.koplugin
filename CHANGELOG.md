# Changelog

All notable changes to the KOReader Komga Client Plugin will be documented in this file.

## [Unreleased]

## [3.3.0] - 2026-12-07

### Added
- **AVIF & Unsupported Comic Image Support**:
  - Automatically detects comic archives (`CBZ`/`CBR`) containing image formats KOReader cannot natively render (`AVIF`, `JXL`, `HEIF`/`HEIC`) via Komga's pages API, converts unsupported pages on the fly via Komga (`?convert=jpeg|png`), and packs them into an uncompressed `.cbz` archive locally while leaving already-compatible books on the fast direct `/file` download path.
  - Shows a clear foreground notice when conversion is required so users know the download will take longer than usual (background pre-downloads convert silently with no popup).
  - New option (**Downloads & Storage → Convert unsupported images (AVIF): JPEG / PNG / Off**, defaults to `JPEG`).
- **Mark Series & Chapters as Read / Unread**:
  - **Komga Browser**: Long-press any book/chapter to mark it as read or unread (alongside single/bulk download options), or select multiple chapters to bulk-mark them as read or unread. Long-press any series item—or open the title bar menu while inside a series—to mark the entire series as read or unread.
  - **Bookshelf Integration**: Long-press any Komga book to mark it as read or unread from its details dialog, or long-press any Komga series folder tile (in Covers or List view) to open the series or mark the whole series as read or unread.
  - Keeps Komga server progress, local KOReader `.sdr` sidecars (for downloaded books), and Bookshelf's cached book/series tallies in sync immediately.
- **Localization (i18n)**:
  - Added Simplified Chinese, Traditional Chinese, Japanese, and Spanish translations for all new read/unread actions, image conversion settings, and notices.

### Fixed
- **Download & Conversion Notices**:
  - Kept foreground download, conversion, and background-wait notices persistent (`dismissable = false`, no auto-timeout) until download, conversion, and metadata/file finalization complete.
- **Bookshelf Cache Updates**:
  - Fixed `KomgaBookshelf.updateBookProgress` to read, save, and flush via `LuaSettings` properly so pushed reading progress updates cached Bookshelf items and series counts immediately.

## [3.2.0] - 2026-11-08

### Added
- **Per-Library Download Subfolders** ([#16](https://github.com/JimDBh/kokomga.koplugin/issues/16)):
  - New option (**Downloads & Storage → Separate Libraries into Subfolders**, off by default) that places downloaded books into a subfolder named after their Komga library (`<Download Dir>/<Library Name>/...`), combining cleanly with **Download into Series Subfolders** when both are enabled.
- **Only List Writers as Authors** ([#15](https://github.com/JimDBh/kokomga.koplugin/issues/15)):
  - New option (**Display & Appearance → Only list writers as authors**, off by default) that takes a book's author from Komga's Writer role only, instead of every role (penciller, inker, colorist, letterer, cover, editor, translator…). A book with no writer still shows all its authors. Applies to downloaded books' metadata, the browser's list view and Bookshelf; books downloaded before the change keep their author until downloaded again.

### Changed
- **Re-designed Settings Menu**:
  - Re-organized the plugin menu into logical submenus: **Komga Browser**, **Manual Match / Unlink Current Book** (when a document is open), **Server Setup**, **Downloads & Storage**, **Sync & Reading**, **Display & Appearance**, and **Cache**.
- A person credited in several roles is listed once as an author, not once per role.

### Fixed
- **Bookshelf Integration**:
  - Fixed badge and progress bar incoherence on Komga shelves where downloaded books lost their Komga source identity, causing page-count pills to overwrite the downloaded tick badge and local metadata refreshes to clobber Komga reading progress and series badges.
  - Reconciled Komga `readProgress` with local KOReader `.sdr` sidecars for downloaded books, updated cached shelf records immediately when progress is pushed or a document closes, and stopped unread books from showing a `0%` progress bar.
  - Removed conflicting book-level reading status badges from series folder cards.

## [3.1.0] - 2026-10-14

### Changed
- **Bookshelf Integration**:
  - Komga now joins [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) through its official shelf source API instead of hooking into Bookshelf's internals, so Komga shelves keep working across Bookshelf updates. Requires Bookshelf v5.4.0 or later; with an older Bookshelf, Komga shelves don't appear.
  - Komga's list, sort and filters are now set in Bookshelf's shelf editor (long-press a Komga shelf), where its "Server order" would be. Picking Komga as a shelf's source just asks which list to show.
  - Add Komga shelves from Bookshelf's shelf editor (**Source / grouping → Komga**). **Options → Add Komga Shelf to Bookshelf** has been removed.
  - Series show their cover in the shelf's folder style, and their badge counts books read out of the total (e.g. 8/12), like a local folder's.
- **Fewer Notices**:
  - "Saved" is shown only when nothing opens the book afterwards (Download & Open, the next-chapter prompt and Bookshelf open it instead).
  - Bulk downloads show one notice when they start and one when they finish, instead of two per book. A failure still shows.
  - No "Updated" notice after changing a setting (the menu shows the new value), and no "Checking server progress" notice before a manual pull's result.

### Fixed
- **Bookshelf Integration**:
  - A series or collection opened for the first time loads with its first page of covers behind one "Loading from Komga…" notice, instead of drawing empty, then without covers, then whole.
  - Returning from a book to a Komga series in Bookshelf no longer leaves the series empty.
  - Download & Open from a book's long-press dialog now opens the book once it has downloaded.

## [3.0.0] - 2026-09-25

### Added
- **Bookshelf Integration**:
  - Komga is now a shelf source in the [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) home screen plugin, showing All Series (default), Keep Reading, On Deck, Recently Read Series, Recently Added Series, Recently Added Books, One-Shots, or Collections. Add one from Bookshelf's shelf editor (**Source → Komga…**) or from **Options → Add Komga Shelf to Bookshelf**.
  - All Series pages from Komga as you browse, with Komga's sorting (title, recently added / updated / read, release date, book count) and filters (read status, library, publication status). Every other list can be filtered by read status. Each filter takes any combination of values.
  - Series and collections open as folders inside Bookshelf. Series show an unread / total badge when Bookshelf's folder badge is on, and fully read series are marked finished. Books show their Komga cover, summary (or their series' summary when a chapter has none), read state, and a tick once downloaded; tapping one that isn't downloaded offers to download it through kokomga, so progress sync and the next-chapter flow keep working.
  - Only book details and covers are fetched; pull down on a Komga shelf to refresh it from the server. Komga shelves display as covers.
- **Remove Finished Chapters**:
  - New option to keep only the last N chapters of a series (off by default). Moving to the next chapter quietly deletes older chapters of that series that are marked finished; their reading position, highlights, and notes are kept.
- **Localization (i18n)**:
  - Added Simplified Chinese, Traditional Chinese, Japanese, and Spanish translations for all new Bookshelf and chapter options.

### Changed
- **Offline Next-Chapter Transitions**:
  - kokomga now remembers each book's next book, so a downloaded next chapter opens at the end of a book even without a connection, and faster when online.
- **Komga Progress Option**:
  - "Use Komga server progress when available" now covers sending progress too, not only fetching it. When it is off, Komga books sync through KOReader's progress sync like any other book.

### Fixed
- **Progress Sync Error Message** (#13, thanks @PoebelPogge):
  - KOReader's progress sync now syncs a Komga book with Komga only, never with the KOSync server, where it failed with an error (e.g. HTTP 405) when that server isn't a KOSync server. KOReader still decides when to sync, connects to Wi-Fi for it (and disconnects again after a push on suspend), and reports the result. Komga books no longer need a KOSync account for this.

## [2.2.0] - 2026-09-20
### Added
- **Collections Browsing** (#9, thanks @Gunflame13):
  - Added a "Collections" entry to the home menu to browse Komga collections and drill into the series each one contains.
- **One-Shot Browsing** (#9, thanks @Gunflame13):
  - Added a "One-Shots" entry to the home menu listing every one-shot on the server, sorted alphabetically by displayed title.
  - Sorting is accent- and case-insensitive, and orders punctuation before digits before letters.
- **Disable Readest Sync for Komga Books**:
  - Added a setting (default off) that suppresses the Readest plugin's per-book sync for any book managed by kokomga, even when Readest auto-sync is enabled globally. Side-loaded books and Readest's own library-wide sync are unaffected.
- **Localization (i18n)**:
  - Added Simplified Chinese, Traditional Chinese, Japanese, and Spanish translations for all new collection, one-shot, and Readest options.

### Changed
- **One-Shot Download Location** (#9, thanks @Gunflame13):
  - One-shots now download to the root download folder instead of a per-series subfolder, since a one-shot's series contains only that book. One-shots downloaded before this change remain in their old series subfolder and are not migrated, so they may show as not downloaded.
- **Recently Added Books** (#9, thanks @Gunflame13):
  - Now sourced from Komga's `/api/v1/books/latest` endpoint instead of querying books sorted by creation date.
- **Home Menu Row Sizing** (#9, thanks @Gunflame13):
  - The home menu now sizes its rows to the number of entries it actually has, so the added entries stay on a single page, falling back to fewer rows on short screens.

### Fixed
- **Readest Cross-Document Progress Sync**:
  - Fixed the next chapter opening on its last page during automatic chapter transitions. The Readest plugin could apply the previous chapter's reading position to the newly opened chapter; because its apply path only moves forward and clamps an out-of-range page, every auto-advanced chapter jumped to the end, was marked finished, and pushed that position back to the Readest cloud.
  - Readest progress is now rejected when it arrives through a reader that is no longer the active one, or when both the file checksum and the page count disagree with the open document. Legitimate cross-device resumes are unaffected.
  - Readest's pending background pull and delayed push are now cancelled before switching documents.

## [2.1.0] - 2026-07-14

### Added
- **Multi-Chapter Background Pre-Downloading**:
  - Configurable setting under options to auto-download the next N chapters/books in the background (setting to `0` disables it).
  - Runs sequentially in a background subprocess to avoid any UI lag or blocking during reading.
  - Added cooperative polling (1-second check interval) and standby lock management to prevent the device from entering sleep mode mid-download.
- **Skip End-of-Book Prompt**:
  - Added a setting to skip the end-of-book prompt and directly open the next book if it has already been pre-downloaded locally.
- **KOReader Action Registration**:
  - Registered the Komga Library Browser as a global KOReader action (`komga_browse`), enabling users to bind gesture shortcuts, key presses, or profiles to launch the browser directly from both the file manager and the reader.

### Changed
- **Coordinated Pre-Download Queue**:
  - Restricted background pre-downloads to exactly 1 concurrent subprocess to preserve device battery and bandwidth.
  - Implemented smart foreground waiting/polling if the user opens a chapter that is currently pre-downloading in the background, preventing duplicate network downloads and file corruption.
  - Cascade-triggers subsequent pre-downloads only when the user changes chapters during an active run, eliminating redundant check requests.
- **Silent Background Logs**:
  - Replaced the visual background pre-download completion toast with silent background logs to avoid interrupting the reading flow.
- **Localization (i18n)**:
  - Added complete Simplified Chinese, Traditional Chinese, Japanese, and Spanish translations for all new pre-download options, settings, and dispatcher actions.

### Fixed
- **Dispatcher Actions**:
  - Fixed the manual sync action (`komga_sync_now`) which had an incorrect `"none"` category and missing event method, ensuring it now correctly dispatches and triggers manual synchronization.
- **Home Screen Return Behavior**:
  - Aligned browser window stack properties and resolved settings menu stack retention to ensure closing the browser correctly returns to launcher/homescreen plugins (e.g. Simple UI) instead of showing the book file manager.

## [2.0.1] - 2026-07-09

### Fixed
- **File Extension Handling**:
  - Fixed an issue where books ending with decimal volume or chapter numbers (e.g., `xxx-vol-12.5`) would be downloaded without their extensions, preventing KOReader from recognizing them.
  - Refined extension validation to check specifically for the expected extension when the media type is known, ensuring even mismatched metadata extensions are corrected (e.g., ensuring a `.cbz` file is always saved as `.cbz` even if named `.pdf` on the server).
  - Maintained general non-numeric extension validation for fallback cases when the media type is unknown.

## [2.0.0] - 2026-06-24

### Added
- **Manual Book Matching & Side-loading**:
  - Added support to manually match side-loaded books to Komga IDs with local fallback metadata support.
- **Bulk Download in Browser**:
  - Selection gesture on book items (tap to toggle selection with checkmark overlays directly on cover images).
  - Contextual menu triggered by holding any book item to view download options (long-press is ignored for non-book entries).
  - Clear, simplified options to download selected books, download all books on the current page, or cancel (excluding duplicate/already downloaded books seamlessly).
- **Aesthetic Cover Indicators**:
  - Added visual indicators for local download status ("↓") on both list and grid item covers.
  - Implemented real-time reading progress indicators ("New", "Done", page/total pages, or raw page count) for list and grid views in the browser catalog.
- **Series Title Omission**:
  - Omitted prepending the series name from book titles when browsing books within a specific series since the series title is already displayed as the main title bar header.
  - Retained the series name prefix in multi-series lists (e.g. "Keep Reading", "On Deck", "Recently Added Books") for proper context.
- **Series Cover Image Download**:
  - Automatically downloads the series cover art (`.cover.<ext>`) to the series subdirectory on successful book download if no series cover is present, enabling folder-level cover previews in KOReader's coverbrowser.
- **Improved List Mode UI Layout**:
  - Made the list-mode separator lines significantly more distinct by changing the color to a darker mid-gray (`COLOR_GRAY`) and dynamically scaling the line height (`delimiter_h`) based on the device's screen scale factor.
  - Added wider, more balanced horizontal padding (left and right) on list view rows to give them elegant margins and breathe better on a wider variety of display devices.
- **Multi-language Localization**:
  - Added complete localization dictionaries for Traditional Chinese (`zh_TW`/`zh_HK`), Japanese (`ja`), and Spanish (`es`).

### Fixed
- **Memory Safety & Mutex Crash Prevention**:
  - Re-architected item layout rendering to avoid calling native `:getSize()` on un-parented `TextWidget` instances, eliminating the intermittent Freetype-related "pthread_mutex_lock called on a destroyed mutex" crash in KOReader.
  - Eliminated custom manual memory/badge tracking and destruction logic in favor of KOReader's native garbage collector and widget parenting lifecycle.
- **Robust Type Checking**:
  - Added defensive type verification (`type(...) == "table"`) on both `book` entries and `readProgress` objects to prevent the runtime error "attempt to index local 'readProgress' (a function value)".
- **KOSync Settings Integration**:
  - Aligned syncing actions to depend purely on native KOSync configuration state. Removed redundant custom sync interval options, background progress push loops, and offline Wi-Fi connection prompt warnings.
- **Dead Code & Import Cleanup**:
  - Removed multiple unused local variables, duplicate imports, and obsolete helper functions (`sanitize_for_settings`, custom recursive folder creation, etc.) to optimize the plugin's memory footprint.

---

## [1.0.0] - 2026-06-21

### Added
- **Authentication & Network Configuration**:
  - Automatic prompts to configure Server URL and API Key upon first startup.
  - Auto-generation of API keys using temporary Username/Password entry (credentials are not stored).
  - Interactive prompts to enable Wi-Fi connection if inactive when launching the browser.
- **Optimized Menu & Navigation Integration**:
  - Integrated the kokomga entry point into KOReader's search menu under "kokomga".
  - Cleaned up obsolete standalone and non-browser menus.
  - Increased hamburger icon size for better touch targeting on e-ink devices.
- **Enhanced Browser Layouts & Filtering**:
  - Re-implemented search and browse filters as checkboxes, allowing combination filters (e.g., "unread" and "in progress" together).
  - Implemented a coverless list view option with row height optimization to maximize single-page content.
- **Progress Synchronization & Behavior**:
  - Custom intercept of KOReader's native `kosync` to bypass standard synchronization and sync progress directly with the Komga server for matched books.
  - Added a configuration toggle to automatically set the reading direction to Right-to-Left (RTL) when opening books.
- **Performance & API Updates**:
  - Removed hardcoded cap restrictions (size 50-100) on list endpoints.
  - Integrated lazy, server-side paginated loading for browsing libraries and series.
- **Plugin Localization & Standards**:
  - Created standard `_meta.lua` metadata configuration.
  - Implemented system-wide i18n support.
