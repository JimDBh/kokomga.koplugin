# KOReader Komga Client Plugin (kokomga)

A KOReader plugin that connects to your Komga server. It provides a native library browser to check your Komga catalog, download books directly to your device, and keep your reading progress perfectly synchronized.

## Highlights

* **Catalog Browsing**: Explore your entire Komga server—including libraries, collections, one-shots, recently added, and on-deck books—with cover thumbnails, list or grid views, read status filters, and quick actions to mark chapters or entire series as read/unread.
* **Bookshelf Integration**: Add Komga shelves—All Series with Komga's sorting and filters, Keep Reading, On Deck, recent series and books, one-shots, and collections—to the [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) home screen, with read-state badges, read/unread actions, and direct downloads.
* **AVIF & Unsupported Image Support**: Automatically detects comic archives (`CBZ`/`CBR`) containing formats KOReader cannot natively render (`AVIF`, `JXL`, `HEIF`/`HEIC`), converts unsupported pages via Komga on the fly to JPEG or PNG, and packs a ready-to-read `.cbz`.
* **Bulk Downloads**: Easily queue multiple books or download all remaining unread books in a series directly from the browser view.
* **Background Pre-Downloading & Chapter Cleanup**: Pre-download the next $N$ chapters sequentially in the background while reading, and optionally keep only the last $N$ chapters of a series on your device, removing finished ones as you move on.
* **Smart Next-Chapter Transition**: When you turn the last page, the plugin can instantly open the next book if it's already on your device—even offline—or download it over Wi-Fi and open it automatically.
* **Automatic Book & Folder Metadata**: Downloads automatically fetch rich metadata (authors, summaries, and series indexes) and save folder cover art for file browser plugins.
* **Progress Syncing**: Keep your reading progress in sync directly with your Komga server, without needing to configure it as a KOSync server.
* **Auto RTL for Manga**: Automatically sets your reading layout to Right-to-Left (RTL) when opening manga matched with your Komga server.

---

## Documentation

For detailed installation guides, configuration walk-throughs, troubleshooting, and feature deep-dives, please visit our [**GitHub Wiki**](https://github.com/JimDBh/kokomga.koplugin/wiki).

---

## Screenshots

*(Note: The screenshots below are for reference and may not exactly reflect the newest version)*

<table>
  <tr>
    <th width="50%">Browser Grid View</th>
    <th width="50%">Browser List View</th>
  </tr>
  <tr>
    <td><a href="screenshots/browser_grid.png"><img src="screenshots/browser_grid.png" alt="Browser Grid View"></a></td>
    <td><a href="screenshots/browser_list.png"><img src="screenshots/browser_list.png" alt="Browser List View"></a></td>
  </tr>
  <tr>
    <th>Setup &amp; Settings</th>
    <th>Auto-Download Next Chapter</th>
  </tr>
  <tr>
    <td><a href="screenshots/options_screenshot.png"><img src="screenshots/options_screenshot.png" alt="Options & Setup"></a></td>
    <td><a href="screenshots/auto_download_next.png"><img src="screenshots/auto_download_next.png" alt="Auto-Download Next Chapter"></a></td>
  </tr>
  <tr>
    <th>Bookshelf: Komga Series</th>
    <th>Bookshelf: Series Chapters</th>
  </tr>
  <tr>
    <td><a href="screenshots/bookshelf_series.png"><img src="screenshots/bookshelf_series.png" alt="Komga series in Bookshelf, with unread / total badges"></a></td>
    <td><a href="screenshots/bookshelf_chapters.png"><img src="screenshots/bookshelf_chapters.png" alt="A Komga series' chapters in Bookshelf"></a></td>
  </tr>
</table>


