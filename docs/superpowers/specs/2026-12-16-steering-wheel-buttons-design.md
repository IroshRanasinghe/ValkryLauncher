# Steering wheel buttons: design

Date: 2026-12-16
Status: approved 2026-12-16

## Why

Some drivers have a multifunction steering wheel and want to control the launcher without touching the screen. Changing the radio station and going to the home screen were examples. The driver decides what each button does.

## Goals

- The driver presses a wheel button in Settings, then chooses an action for it.
- Buttons work over Maps and other apps as well as in the launcher.
- A button with no action works exactly as it did before.
- The driver can see whether a button reaches the launcher at all.

## Not included

- Support for individual car player brands, or for buttons the player never passes to Android.
- Tuning the car player's own FM radio. Its wheel buttons are left alone unless the driver gives them an action.
- Double presses and button combinations.

## Approaches

| Way | Trade-off |
|---|---|
| **A. Accessibility service (chosen)** | Works over other apps. The driver must turn on one permission. |
| B. Only while the launcher is on screen | No permission, but stops when Maps is open. |
| C. Support each player brand | Could reach more buttons, but needs every model for testing. |

A was chosen because drivers use the wheel most while Maps is open. B is kept as the fallback when the permission is off.

## The settings page

A new **Steering wheel** tile in Settings:

```
Steering wheel                        [ + Add button ]
------------------------------------------------------
! Buttons only work on the launcher screens.  [Turn on]
------------------------------------------------------
Button           Press               Hold
Next             Next song/station   -                x
Mode             Open radio          Open music       x
Button 312       Voice command       -                x
```

- The warning row appears only while the permission is off. **Turn on** first explains what the permission is for, then opens Android's accessibility settings.
- **Add button** shows "Press a button on the steering wheel". When a press arrives it shows "Button received" and the button's name, then asks for the press action and an optional hold action.
- Pressing a button that is already listed opens it for editing.
- After 10 seconds without a press it shows "No button received" and suggests the player's own "Steering wheel" or "Key learning" app.
- The list starts empty, so nothing changes until the driver adds a button.

## Actions

| Group | Actions |
|---|---|
| Go to | Dashboard, navigation, music, radio, phone, reverse camera, any installed app |
| Sound | Next, previous, play/pause, volume up, volume down, mute |
| Calls | Answer, hang up |
| Other | Voice command, navigate to Home, navigate to Work, day/night theme |

- Actions reuse the launcher's existing code for voice, media, calls and opening apps.
- Actions that show a launcher screen bring the launcher to the front first.
- Mute pressed again restores the previous volume.
- Next, previous and play/pause control whichever player is active. This needs the notification access the launcher already asks for.
- Answer and hang up press the matching button in the phone app's call notification, as the call banner does. They do nothing if the player's phone app shows no such notification, or its button labels are not in English.

## How it works

1. A new Android accessibility service receives key presses. It asks only for key events and does not read screen content.
2. The launcher gives the service the list of buttons that have an action. The service keeps those presses and passes every other press on unchanged.
3. Presses go to the launcher's Dart code, which tells a press from a hold and runs the action. A hold is 600 ms.
4. A button with no hold action acts as soon as it is pressed. A button with a hold action waits for release or 600 ms.
5. With the permission off, the launcher's own window receives the keys instead. Only one of the two paths is active at a time, so a press never runs twice.
6. If the launcher is not running, the service passes every press on unchanged.
7. Buttons are identified by Android key code, or by scan code when Android does not know the key. They are saved with the other settings.

## Fixes to existing behaviour

These apply to everyone, with or without a mapped button:

- **Home opens the dashboard.** Today it returns to whichever launcher screen was open. It will close open screens first, except the reverse camera while the car is reversing.
- **Previous changes the radio station.** Today it restarts the same station after 3 seconds. Songs keep the restart behaviour.
- **Next and previous reach the favourites from any station.** Today a station that is not a favourite has nowhere to go.

## Limits

- Some players handle wheel buttons themselves and never tell Android. The launcher cannot use those.
- Some players send a press only on release, so hold will not work on them.
- On Android 13 and later, apps installed from a file may need **Allow restricted settings** in the app's info page before the permission can be turned on. The explanation screen will say so.
- If the app is ever published on Google Play, accessibility use needs a declaration and review.

## Testing

- Automated tests: press and hold timing, saving and loading buttons, each action, the settings page, and the radio queue.
- On an Android device or emulator, with simulated key presses: the permission, buttons over another app, unmapped buttons passing through, Home, and Previous on the radio.
- On a real car player with a wheel: must be done by the project owner before release. An emulator cannot prove that a wheel works.

## Left to the builder

File layout, exact wording, icons, and how the action picker looks, following the existing settings pages.
