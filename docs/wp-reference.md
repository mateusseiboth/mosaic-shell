# Windows Phone 8.1 / 10 Mobile reference notes

Notes for keeping Mosaic faithful to the Windows Phone UI. Text and links only:
no Microsoft images, fonts, icons or sounds are copied into this project.

Mosaic lays its UI out for a 432-unit-wide screen. Windows Phone 8 metrics are
given for a 480-unit-wide view, so **Mosaic value = WP value × 0.9**.

## Type and spacing (WP8 theme resources)

Source: Theme resources for Windows Phone — <https://learn.microsoft.com/fr-fr/previous-versions/windows/apps/ff769552(v=vs.105)>

| Resource | WP (480) | Mosaic (432) |
|---|---|---|
| PhoneHorizontalMargin | 12 | 10.8 |
| PhoneVerticalMargin | 3 | 2.7 |
| Page left edge (content) | 24 | 21.6 |
| PhoneFontSizeSmall | 18.667 | 16.8 |
| PhoneFontSizeNormal | 20 | 18 |
| PhoneFontSizeMedium | 22.667 | 20.4 |
| PhoneFontSizeMediumLarge | 25.333 | 22.8 |
| PhoneFontSizeLarge | 32 | 28.8 |
| PhoneFontSizeExtraLarge | 42.667 | 38.4 |
| PhoneFontSizeExtraExtraLarge | 72 | 64.8 |
| PhoneFontSizeHuge | 186.667 | 168 |

- Minimum text size: 15 pt (interaction guidelines, <https://msdn.microsoft.com/ru-ru/library/hh202889(v=vs.105)>).
- Pages keep a 12 or 24 px left margin; tile-like squares sit in a 24 px page padding, 12 px apart (community checklist, <https://learn.microsoft.com/en-us/archive/blogs/africaapps/uxui-guidelines-for-windows-phone-8>).

## App bar, pivot, system tray

- App bar: fixed 72 px tall in portrait (<https://learn.microsoft.com/en-us/previous-versions/windows/apps/ff431813(v=vs.105)>) → 64.8 in Mosaic. Up to 4 round buttons, "…" opens labels and menu items (lower case).
- Pivot header: fixed height; one or two words per header (<https://learn.microsoft.com/en-us/previous-versions/windows/apps/hh202919(v=vs.105)>). The app title above it is small caps.
- System tray (status bar): 32 px on WP8 (from memory of the platform; not found in the docs searched) → ~26–29 in Mosaic.

## Start screen tiles

Source: Tiles for Windows Phone 8 — <https://learn.microsoft.com/cs-cz/previous-versions/windows/apps/hh202948(v=vs.105)>

- Flip/Cycle tile images at WXGA (768 px wide, 1.6× of 480): small 159×159, medium 336×336, wide 691×336.
- Derived spacing: 691 − 2×336 = 19 px ≈ **12 units at 480** between tiles; 480 − (2×210 + 12) = 48 → **24 units** page margin on each side. In Mosaic: margin 21.6, gap 10.8, small ≈ 89, medium ≈ 189, wide ≈ 389 (WP 8.1 default two-medium-column layout).
- WP 8.1 added a third column option ("show more tiles"), transparent tiles over a background image (<https://blogs.windows.com/windowsexperience/2014/08/11/4-tips-for-a-standout-start-screen-on-your-windows-phone/>).
- Editing: tap and hold a tile to enter edit mode; drag to move; on-tile controls to unpin (top-right) and resize (bottom-right); small/medium/wide (<https://www.phonearena.com/news/Windows-Phone-8-start-screen-gets-a-facelift-with-free-moving-resizable-tiles_id31455>, <https://dl-pc-support.connect.panasonic.com/itn/manual/fze1/e1mk1-rm-Win10Mbl-M-20170414/om01/id_om01_0006.htm>). While editing, the other tiles recede (smaller, dimmer).

## App list

- Letter headers and the letter jump grid date from WP 7.5 "Mango", as does search with live results that narrow as you type (<https://blogs.windows.com/windowsexperience/2011/07/08/navigation-improvements-coming-in-mango/>). Headers appear once there are enough apps (≈45).
- Windows 10 Mobile: search box at the top of the list, "Recently added" above the alphabetical list (as in desktop Windows 10, <https://www.shsu.edu/dept/it@sam/tech-tutorials/windows-10/win10startmenu.html>).

## Action Center (10 Mobile)

- First row of quick actions always visible; "Expand"/"Collapse" shows the rest. Before build 14322 only the four primary actions could be chosen; from 14322 they could be added, removed and rearranged in Settings → System → Notifications & actions, by holding and dragging like tiles (<https://windowsreport.com/customize-quick-actions-action-center-windows-10-mobile/>).
- Redstone added a brightness slider under the quick actions (<https://windowsreport.com/?p=40543>).
- Notifications grouped by app, newest first; swipe right to dismiss, "Clear all" (<https://blogs.windows.com/windowsexperience/2016/06/10/four-tips-to-get-the-most-out-of-your-action-center/>).

## Behaviours to keep

- Back always does something: closes overlays (keyboard, menus, Action Center), steps back inside apps, leaves Start edit mode.
- Tilt on every tappable item; turnstile between pages and when opening apps.
- Lower-case headers and menu items, small caps for app titles.
