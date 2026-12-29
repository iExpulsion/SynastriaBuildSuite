# Changelog

## 1.9.0

### Shared Perks

- **Class-Only Misc Perks:** Applying a build no longer turns off Misc perks that only the current class has, like a
  Shaman's Automatic Totems, because the list was made on another class. They show as **Not Chosen** and are left as
  they are until you choose, and saving a build on that class adds them to the list.
- **Use Current Perks:** Updating Shared Perks from one character keeps the perks and options only your other classes
  have. It used to drop them.
- **With Companion:** If you also use Synastria Companion, its new perk loadouts use the same Shared Perks, so a change
  in either addon shows in both. Build Suite works the same without it.

### Perks

- **Collapsible Categories:** Click a category's heading to collapse it, and again to open it. Build Suite remembers
  which ones you collapsed.
- **Rank and Status Columns:** Your rank and how each perk compares with your character have their own columns, and
  fully ranked perks show a green **Max**.
- **Rank Preview:** A perk's details show what it does at your rank, the next one and its top rank.
- **Hunter Pet Aspects:** Builds already saved your pet's aspects; now you can see and change them. The Beastmaster
  Hunter set's perks show every aspect as an icon, with how many the build's set bonuses allow. Click one to turn it on
  or off in the build. **Apply Build** lists each aspect that will change.
- **Perks You Can't Switch:** Perks that can't be activated or deactivated no longer have a checkbox. Hover one to
  see why.

### Build Card

- **New Layout:** The card is wider and shorter, so it's easier to read on Discord. Offensive, Defensive, Support and
  Utility perks sit side by side with their icons, above talents, gear and affix priority. With only some sections
  checked, such as Perks and Talents, class perks move beside the talent trees to fill the space.
- **Header:** Shows the class icon, talent split and number of perks.
- **Affix Priority:** One numbered column, with room for the longer names.
- **Pet Aspects:** The card lists the build's Hunter pet aspects.
- **Perk Sets:** Perks in a set are listed together under the set's name, with how many the build has.
- **Long Option Lists:** A perk's options go on to another line instead of being cut off.

### Window

- **Wider Window:** There's more room for perk names and details, talent trees and the other tabs.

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
