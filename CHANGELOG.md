# Changelog

## 1.8.1

### Themes

- **Classic:** Tabs sit side by side with sharp edges, and the open one runs into the page below it.
- **DragonUI:** Dropdowns are as big as the buttons beside them, and titles sit in the middle of the title band.

## 1.8.0

### Themes

- **DragonUI:** With DragonUI installed, the **Theme** menu in the title bar offers a DragonUI theme: metal-framed
  windows on rock, red buttons, and DragonUI's own dropdowns, checkboxes and scroll bars.
- **Cognac:** Scroll bars have a gold capsule for their thumb, and button labels sit centered on their plates.
- **A Missing Theme Stays Picked:** If a theme you picked comes from another addon, such as DragonUI, and that addon
  is off for a session, Build Suite draws its default theme meanwhile and goes back to yours once it's back.
  Hovering the **Theme** menu says so.
- **Themes from Other Addons:** Theme pack addons can add their own themes to the **Theme** menu.

### Menus and Text

- **Templates Menu:** The templates a build can load are listed by name under a **Load** heading, with **Save** and
  **Manage** under **Templates**, instead of repeating "Load:" and "as Template" on each.
- **Menus Fit Their Choices:** Dropdown menus grow to fit their longest choice instead of cutting it off.
- **Dropdown Tooltips:** Hovering a dropdown shows its choice in a tooltip only when the choice is cut off.
- **Tooltips and Hints:** Tooltips and hints across the window are shorter and read the same for every class.

## 1.7.2

### Fixes

- **UI Scale Addons:** With an addon that sets its own UI scale, such as DragonUI, Build Suite's windows came up at
  the wrong size after a login or reload until Snap to Pixels was toggled. They now follow the UI scale whenever it
  changes.
