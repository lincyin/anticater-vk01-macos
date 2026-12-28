# DialBar user guide

[Download the 1.1.1 disk image](https://github.com/lincyin/anticater-vk01-macos/releases/download/v1.1.1/DialBar-1.1.1-arm64.dmg) · [Build from source](../README.md#build-from-source) · [Troubleshooting](#troubleshooting)

DialBar runs natively on Apple silicon with macOS 14 or later. You do not need Rosetta 2 or the Intel-only ANTICATER app. DialBar configures the Jieli version of the ANTICATER VK-01 over USB and leaves the existing firmware in place.

## Install DialBar

- **DMG** — open the disk image, drag DialBar to Applications, and eject the disk image. If you downloaded the ZIP instead, extract it and move the app to Applications.
- **Homebrew** — follow the [source installation instructions](../README.md#homebrew) to build locally, then run `dialbar`.

The DMG and ZIP contain the same ad hoc signed app. Apple has not notarized it. If macOS cannot verify the developer, check the [first launch guidance](../README.md#first-launch). A warning about malware or damaged files is a reason to stop.

## Open the menu

1. Open **DialBar** from Applications or run `dialbar` if you installed with Homebrew.
2. Connect one knob with a USB data cable. Click the **dial icon** in the macOS menu bar. DialBar has no main window or Dock icon.
3. Wait for **VK-01 · Connected**. The seven profiles appear at the top. The five rows below them show the gesture assignments. **Indicator** controls the light on the knob. **More** contains profile management, backups, and the preview tool.

<img src="images/menu.png" alt="The native DialBar menu with a checkmark beside Everyday" width="373">

DialBar follows the first English or Chinese entry in the macOS preferred language list. All Chinese variants use Simplified Chinese. English is the fallback. If you change the language for this app in macOS, reopen DialBar when prompted. The language setting does not rename custom profiles or change the knob.

## Try a profile without writing

Select **Music** from the main menu. Starting from **Everyday**, this changes only three gestures. Pressing toggles playback. Holding and turning left or right skips to the previous or next track. Turning without pressing still adjusts the volume.

<img src="images/review.png" alt="The pending Music changes and the Discard, Later, and Write to Knob buttons" width="348">

| Choice | Effect |
| --- | --- |
| **Discard** | Throw away all pending edits. The knob stays as it was. |
| **Later** | Keep the draft for this session. Reopen the menu to edit another gesture or review the pending changes. |
| **Write to Knob** | Back up the current configuration, write the changes over USB, and read the result back. Keep the cable connected until verification finishes. |

A **checkmark** identifies a profile matching the last device read. A **dash** marks a different pending profile or an edited row. If no profile matches the configuration, the menu may have no checkmark. Selecting a profile that makes no change requires no write.

After choosing **Later**, use **More → Preview Actions**. Choose **Turn Left**, **Press**, or **Turn Right**. Turn on **Hold** to preview a held turn. This preview sends no key events. Choose **Discard Changes** in the main menu to clear the draft, or **Write … Changes** to return to the review.

## Gesture reference

For a held turn, press down on the knob and keep it pressed while rotating. The two directions are separate gestures.

| Profile | Turn left | Turn right | Press | Hold and turn left | Hold and turn right |
| --- | --- | --- | --- | --- | --- |
| Everyday | Volume down | Volume up | Toggle mute | Dim display | Brighten display |
| Music | Volume down | Volume up | Play or pause | Previous track | Next track |
| Reading | Page Up | Page Down | ⌘0 | ⌘− | ⌘= |
| Browsing | ⌃⇧Tab | ⌃Tab | ⌘R | ⌘[ | ⌘] |
| Video Editing | ← | → | Space | ⇧← | ⇧→ |
| Drawing | [ | ] | ⌘Z | ⌘− | ⌘= |
| Slides | ← | → | B | Home | End |

**⌘** means Command, **⌃** means Control, and **⇧** means Shift. The Everyday profile matches the tested unit's original bindings. Other units may differ. The remaining profiles use common shortcuts. The active app, its shortcuts, and your keyboard layout determine the actual result.

## Change one gesture

To keep the two brightness controls but use the press for playback, open **Press → Play / Pause** while using Everyday. Review the single change, then choose **Write to Knob**.

Other options under each gesture include a left mouse click, a media key, a shortcut, or a timed key sequence.

- **Shortcut** — choose **Record Shortcut**, type one key combination, and select **Review Changes**. Esc cancels recording. Choose modifier buttons and a key manually for shortcuts macOS intercepts.
- **Key Sequence** — add steps with **+**, select a step to edit it, and remove it with **−**. **Delay Before Step** is measured in milliseconds, from 0 to 60,000. A sequence can have at most 18 steps and 19 key entries in total. Each modifier counts as one entry.
- **Review Changes** opens a draft. The device changes only when you select **Write to Knob**.

## Adjust the indicator

**Indicator → Turn Indicator On** or **Turn Indicator Off** changes the light's power setting. Open **Indicator → Color & Brightness** to adjust the switch, brightness slider, or color swatches. Expand the **RGB** row for individual red, green, and blue sliders. Review and confirm the changes.

The tested unit's light was **off** with pure green (`#00FF00`) and **100% brightness** stored. It stays dark while the switch is off or brightness is zero. The two brightness gestures in Everyday control the **display**, independently of the knob's light.

## Save a profile or restore a backup

**More → Save Current Profile** saves the current draft, including the indicator when available, on this Mac. Give it a unique name of up to 32 characters. A bookmark icon marks the saved profile in the main menu. Built-in profiles change only gesture assignments. A saved profile can also change the indicator. **More → Delete Profile** removes only the local copy.

**More → Restore Backup** can show up to three snapshots.

- **First Connection** preserves the first successful read for this macOS account.
- **Before Last Write** preserves the configuration from just before the most recent write attempt. This entry appears once the app has made that backup.
- **Earlier Backup** keeps a previous distinct configuration. If a restore was interrupted, check this option for the snapshot you were trying to restore.

Choose a snapshot, review the changes, and select **Write to Knob** to restore it. Keep the knob connected. Backups are shared across compatible knobs on the same account. Check the proposed changes before switching between physical units.

Profiles and backups live in `~/Library/Application Support/DialBar/`. They can contain keyboard sequences. Keep them private. You can quit via **More → Quit DialBar** once the write is verified. The knob retains its settings.

## Bluetooth and USB

DialBar 1.1.1 uses a USB data cable for configuration. The Mac can recognize a Bluetooth knob as a keyboard even when DialBar says **Disconnected**. That status refers to the USB configuration interface.

On the tested unit, macOS identified the Bluetooth Low Energy device as **ANTICATER**. Two separate read-only checks over Bluetooth returned the same 384 bytes as the USB backup. This was an independent protocol test. It did not test wireless writes or confirm every physical gesture. Device names and firmware may vary.

## Troubleshooting

| Symptom | What to try |
| --- | --- |
| Disconnected or grayed-out profiles | Use a data cable, connect one supported knob, quit other configuration tools, and select **Try Again**. A Bluetooth connection alone will not appear as connected in DialBar. |
| The preview looks right but the knob behaves as before | Open the menu, check for a dash, and confirm pending changes. Previewing or saving a profile alone leaves the device unchanged. |
| A shortcut behaves differently | Check the active app's bindings and keyboard layout. The knob sends physical key positions. |
| The screen brightness keys have no effect | Check whether the display accepts macOS brightness controls. The indicator slider affects only the knob. |
| A write fails or the cable comes loose | Reconnect, choose **More → Read Again** if available, and check all five assignments and the indicator. Use **Restore Backup** if needed. The firmware cannot guarantee recovery after power loss. |
| An edit cannot be written safely | Keep any unrecognized action unchanged. DialBar refuses to overwrite a gesture it cannot restore. Try editing just one supported gesture. |
| No backup can be saved | Check free space and folder access. DialBar stops if it cannot read an existing backup. Preserve the files before investigating. |

[Back to the project](../README.md)
