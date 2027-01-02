# Using this fork on iPhone

## Touch and zoom

Pinch to Zoom is on by default. Pinch around the part of the desktop you want to enlarge. Keep both fingers down to pan after a pinch, or drag with three fingers to pan at any time. A two-finger drag scrolls the remote app at every zoom level.

The app remembers zoom and position for each host. **Reset Zoom** in the session menu returns to the full view. Temporary movement to avoid the keyboard is excluded from the saved position.

Choose **Tap to click** in the session menu or Settings to click directly under your finger. Hold and move to drag. Choose **Touchpad** for relative cursor movement.

## Session controls

The toolbar opens the session menu, toggles the keyboard and shows the host's open windows. The window button becomes available when the host reports its operating system. It opens Mission Control on Mac and Task View on Windows.

Tap with three fingers to toggle the keyboard. **Auto Keyboard** can also open it after a tap over a text cursor. Selectable text can trigger it, and custom cursors may go undetected. The view moves only when the keyboard would cover the tapped spot or, without a recent tap, part of the stream.

## Extra keys

Tap an arrow above the keyboard to move once, or hold it to repeat. Tap **…** to show a second row with Esc, Tab and modifiers. Swipe left on that row for Home, End, Page Up, Page Down, Insert and F1–F12.

Tap a modifier to hold it down on the host. For example, tap **Shift** and then use the arrows to select text. Tap **Shift** again, close the extra row or dismiss the keyboard to release it.

## Dictation

Click a text field on the host, open the iPhone keyboard and tap its microphone. Keep the remote cursor in that field while you speak so corrections land in the right place.

OpenParsec sends the words as keystrokes without using either clipboard. The keyboard assumes a US layout and converts curly quotes and dashes to plain punctuation. Use **Paste** for emoji, other scripts or exact formatting.

## Copy and paste

Select text on the host and tap **Copy** in the menu or keyboard bar. Text copied on the host also reaches the phone while the stream is active. Received text stays on this device to avoid sending it back through Universal Clipboard.

Tap **Paste** to send the phone's copied text into the focused remote app. Choose Mac or Windows / Linux under **Shortcuts** to match the host's copy and paste keys. **Auto-send Clipboard** is off by default. Turning it on also sends changed clipboard text to the connected host, including text copied before connecting.

The host must [allow clipboard sharing](https://support.parsec.app/hc/en-us/articles/32381443626516-All-Advanced-Configuration-Options). Parsec clipboard sync supports plain text up to 1 MB, including Unicode and multiple lines. The transport uses Parsec user data message 7, as in [VDI Stream Client](https://github.com/mbroemme/vdi-stream-client/blob/849b25d65636b491ec8a4e121b34e17711cdb945/src/parsec.h#L60).

## Sending images

Tap the photo icon above the keyboard or **Send Photo** in the session menu. For a copied image, tap **Paste**. Both send one image as a file. **Auto-send Clipboard** skips images. The file can include the photo’s original metadata.

On a fresh install, choose **Tailscale** from Share, then tap the receiving device. Look under **More** if needed. Both devices must be signed into your account with [Taildrop](https://tailscale.com/docs/features/taildrop?tab=ios) enabled. On a Mac running the command-line client, keep `tailscale file get --loop --conflict=rename "$HOME/Downloads"` running with Taildrop storage configured.

### Go directly to the device picker

On iOS 16 or later, open Tailscale once and create an iPhone shortcut named **OpenParsec Taildrop**.

1. Add **Get OpenParsec Image**. Set **Transfer** to **Shortcut Input**. OpenParsec passes a single-use reference to the image.
2. Add Tailscale’s [Send File](https://tailscale.com/docs/features/mac-ios-shortcuts) action. Set **Files** to the result of **Get OpenParsec Image**. Hold **Destination** and select **Ask Each Time**.
3. In OpenParsec’s session menu, tap **Taildrop Shortcut** → **Default to Device Picker**. Tap **Done** after a transfer to return to your session. To switch back, choose **Default to Share Sheet**.

For a fixed destination, duplicate the shortcut, give it a distinct name and select the device in **Destination**. While connected to that computer in OpenParsec, enter the shortcut name under **Taildrop Shortcut** and tap **Save for This Host**. Saving a blank name restores the default. The mapping uses the Parsec host ID. For temporary Tailscale connections, use the picker so you can select the current device each time.
