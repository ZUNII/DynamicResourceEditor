# Dynamic Resource Editor for MTA:SA v3.2

<p align="center">
  <a href="https://cdn.jsdelivr.net/gh/ZUNII/DynamicResourceEditor@main/.github/media/demo.mp4">
    <img src=".github/media/demo.webp" width="100%" alt="Dynamic Resource Editor demo: templates, live color picker, object selector, start/stop resources, drag and drop, backups and themes">
  </a>
  <br>
  <a href="https://cdn.jsdelivr.net/gh/ZUNII/DynamicResourceEditor@main/.github/media/demo.mp4"><b>▶ Watch the 30-second demo with sound (1080p)</b></a>
</p>

Dynamic Resource Editor (DRE) is a code editor and file manager inside **Multi Theft Auto: San Andreas**. Create, edit and test your resources while you play, in a window that feels like VS Code.

[Features](#-features) · [Installation](#-installation) · [How to use](#-how-to-use) · [Controls](#%EF%B8%8F-controls) · [Security](#%EF%B8%8F-security) · [FAQ](#-faq)

## 🆕 New in v3.1 and v3.2

* **Color Picker & Marker Preview:** Pick colors for `createMarker`, `setMarkerColor` and `tocolor` on a wheel. The code updates live.
* **Drag & Drop:** Drag files onto another resource to copy them there. An existing file is backed up first.
* **Quick Open:** Press `Ctrl + P` to open any file of any resource by name.
* **Resource Control:** A green dot shows running resources. Right-click to start, stop or restart them.
* **Safer Saving:** Lua syntax is checked before saving, unsaved tabs are marked, and you are warned if another admin changed the file.
* **Object Selector:** Far away markers can be selected, and inserted code gets numbered names that never collide.
* **New Templates:** "Fix Marker" and "Music".
* **Faster & More Reliable:** Better Lua formatter, working search (`Ctrl + F`), FX highlighting, and large files open reliably.

## ✨ Features

<table>
  <tr>
    <td width="50%"><img src=".github/media/colors.webp" alt="Color wheel with a live marker preview next to the code"><br><b>Pick colors in your code</b><br>Click the color box behind the values and see the marker change live.</td>
    <td width="50%"><img src=".github/media/select.webp" alt="A selected container with its properties"><br><b>Select objects in-game</b><br>Aim at an object or marker, read its position, rotation and model, and insert it into your code.</td>
  </tr>
  <tr>
    <td width="50%"><img src=".github/media/backups.webp" alt="List of backups with restore buttons"><br><b>Restore backups in one click</b><br>Every save creates a backup. The newest 20 of each file are kept.</td>
    <td width="50%"><img src=".github/media/themes.webp" alt="The editor in different color themes"><br><b>8 themes</b><br>Choose a theme, your own accent color and background dimming.</td>
  </tr>
</table>

<p align="center">
  <img src="https://github.com/user-attachments/assets/49d59ac2-732e-4c99-9020-902de197dcd9" width="100%" alt="Screenshot of the editor in the game">
</p>

* **Tabs:** Edit several files at once. Open tabs come back when you reopen the editor.
* **File Manager:** Create, delete, rename and copy files. The `meta.xml` is updated for you.
* **Batch Copy:** Select several files with `Ctrl` and copy them, with search, filters (All, Maps, Scripts, Shaders) and your 5 most recent targets.
* **Templates:** Insert ready-made code like jump, teleport, slow motion or music markers.
* **Auto-Save & Auto-Restart:** Save when you stop typing and restart the resource right away (both optional).
* **Activity Log:** See who saved, created, renamed or deleted a file.
* **Personal Settings:** Theme, font size and shortcuts are saved per account.
* **Updater:** Update to the newest version with the button in the title bar or `/updateeditor`.

## 📥 Installation

1. Download this repository as `.zip` (**Code → Download ZIP**) and extract it.
2. Rename the folder to exactly `DynamicResourceEditor` and place it in your server's `resources` folder.
3. Add the resource to the "Admin" group in your `acl.xml` (please read [Security](#%EF%B8%8F-security) first):
   ```xml
   <object name="resource.DynamicResourceEditor" />
   ```
4. Start your server and type this in the console:
   ```
   refresh
   start DynamicResourceEditor
   ```

## 🎮 How to Use

> [!IMPORTANT]
> Log in with an account in the ACL group **Admin**. Everyone else can only look at files (read-only mode).

1. Press `F2` to open the editor.
2. Click a resource, then **double-click** a file to open it.
3. Edit your code, or insert one of the **Templates**.
4. Press `Ctrl + S` to save.
5. Something broke? Open **Backups** and click **Restore**.

## ⌨️ Controls

| Key | Action |
| :--- | :--- |
| `F2` | Open or close the editor |
| `Ctrl + S` | Save the file |
| `Ctrl + W` | Close the tab |
| `Ctrl + P` | Open any file by name |
| `Ctrl + F` | Search in the file |
| `Alt + F` | Format the code |

You can change the shortcuts for save, close, open and format under **Preferences → Key Binds**.

**In the file list**

| Mouse | Action |
| :--- | :--- |
| `Double-click` | Open a file |
| `Ctrl + Click` | Select several files |
| `Right-click` | Copy, rename or delete a file; start, stop or restart a resource |
| `Drag` | Copy files to another resource |

## ⚠️ Security

> [!WARNING]
> This tool can read and change the files of your server. Only give the Admin group to people you trust.

* **Admins** (ACL group "Admin", logged in) can edit everything.
* **Everyone else** can open the editor and read resources and files, but not change them.

## ❓ FAQ

**I can't edit anything.**<br>
Log in with an account in the ACL group "Admin", and check that the resource itself is in that group too.

**I saved something wrong. Is my old file gone?**<br>
No. Open **Backups**, find the version you want and click **Restore**.

**Something does not work.**<br>
Check the server console for errors and [open an issue](https://github.com/ZUNII/DynamicResourceEditor/issues).

## 💡 Credits

* Built for the MTA:SA mapping and scripting community.
* Code editor based on [CodeMirror](https://codemirror.net/5/).
* Also by ZUNII: [Object Brush Tool](https://github.com/ZUNII/ObjectBrushTool), a brush for the Map Editor.

⚠️ **Disclaimer:** This tool was 100% generated by AI (Google's Gemini).

Released under the [MIT License](LICENSE).
