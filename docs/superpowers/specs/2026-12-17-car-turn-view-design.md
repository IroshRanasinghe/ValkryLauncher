# Turn the car and keep a side: design

Date: 2026-12-17
Status: approved 2026-12-17

## Why

The driver wants to swipe the car round in Settings, stop on the side they like, and have the launcher keep showing that side.

## Goals

- Swiping the car in Settings → Car → Car picture turns it through a full circle.
- The view it stops on is saved and shown on the home screen, also after a restart.
- A smooth 36-picture set can replace the four views later without rebuilding the feature.

## Not included

- Smooth rotation. It needs pictures from every angle, such as a walk-around video of a real Aqua.
- Turning the driver's own photo. It is one picture; the Flip button stays.
- Turning the car on the home screen. Sideways swipes there already run the driver's gesture actions.
- Front and rear views for paints other than black and grey.
- The top view in the renders.

## Must not happen

- The car jumping in size or position between views.
- Anyone's home screen changing before they swipe the car.
- Hum3D pictures, or other pictures we have no right to use, in the app.

## Approaches

| Way | Trade-off |
|---|---|
| **A. Four views now, ready for more (chosen)** | Works with pictures already in the project. Flips between views instead of turning smoothly. |
| B. Smooth 360° from a 3D model | Best look, but the model must be bought. Ruled out on cost. |
| C. Smooth 360° from a video of a real car | Free, but waits for the filming. Can replace A's pictures later. |

## The setting

```
Car picture
------------------------------------------------------
                 [ picture of the car ]
   <                                              >
                     o  *  o  o
                       Front
          Swipe to turn the car. The home screen
               keeps the side you stop on.
------------------------------------------------------
```

- One swipe moves one view. The order is right side, front, left side, rear, then right side again. Swiping the other way goes back.
- The arrows do the same as a swipe, for screens where swiping is awkward.
- The car swings round as it changes: the old view turns away and fades while the new one turns in, following the direction of the swipe (about half a second). Chosen over a plain slide and fade after trying both in a preview. With Android's "remove animations" setting on, the view changes at once.
- The view is saved as soon as it changes. There is no Save button.
- Paints with no front and rear pictures turn between the right and left sides only.

## Pictures

| View | Source | Paints |
|---|---|---|
| Right side (default) | Today's photo, unchanged | All 11 |
| Left side | Today's photo, mirrored in the app | All 11 |
| Front | Cut from the renders in the project folder | Black, grey |
| Rear | Cut from the renders in the project folder | Black, grey |

- Front and rear use the same 1200 × 474 canvas as the side photos, with the car at matching scale and its tyres on the same ground line. The layout never moves.
- This adds four pictures, expected to be under 0.5 MB in total.
- The renders' own shadows are removed. The app draws a shadow that fits the width of each view.

## Saving the view

- A new setting, `carAngle`, stores degrees: 0 right side, 90 front, 180 left side, 270 rear.
- Degrees are used so that a later 36-picture set can show the nearest picture to the saved angle.
- If the paint has no picture for the saved angle, the right side is shown. The saved angle is kept, so it returns when the paint changes back.

## Where the view is used

| Place | View |
|---|---|
| Home screen, every layout with the car | The saved view |
| Settings → Car picture | The saved view, can be turned |
| Welcome screen | Always the right side, because the car drives in to the right |
| First-time setup | Always the right side |
| Driving effects preview in Settings | Always the right side, so every effect can be seen |

## Driving effects

| Effect | Right and left side | Front and rear |
|---|---|---|
| Turning wheels | Yes, mirrored on the left | No |
| Nose dip and squat | Yes, mirrored on the left | No |
| Road bounce | Yes | Yes |
| Night road | Yes, mirrored on the left | No |

## Testing

- Turning forwards and backwards goes full circle, with four views and with two.
- The saved view survives a restart, and a missing view falls back to the right side.
- A swipe in Settings changes the saved view and the home screen car.
- Own photos, the welcome screen and first-time setup look the same as before.
- Screenshot tests cover front, left and rear on the home screen, in day and night.

## Left to the builder

- Swipe distance and fine tuning of the animation.
- The exact styling of the arrows and dots, following the other settings controls.

## Update: smooth turning for grey (2026-12-17)

The driver wanted smooth rotation, not a flip between four sides. Grey metallic now has it; the other paints keep the behaviour above until they get pictures too.

- 68 pictures in `assets/cars/aqua_photo/grey_turn/` (3.1 MB), one every 5 degrees, made by `tool/car_turn/render.py` from the app's own side, front and rear photos.
- The car follows the finger: a swipe across its full width turns it 300 degrees. A flick runs on for 0.7 s. The arrows turn it to the next side.
- The angle is saved when the finger lifts, to the nearest 5 degrees, and shown on every home layout with the car.
- At exactly right, front, left and rear the original photos are used, so lamps and turning wheels work there as before. Between sides the car only rides the bumps: no turning wheels, lamps, nose dip or night road.
- While it turns, a second set is shown: `grey_move/`, one small picture (560 px wide) for every degree, 5.1 MB. With the 5 degree set alone the car moved in visible steps. Blending neighbours was tried and dropped, as wheels and lamps showed double. `TurnPictures` loads every 4th degree first, then each degree near the car, and gives back those far away. Where the car stops, the sharp picture takes over.
- Turning on the home screen was tried in three layouts and removed: swipes there keep running the driver's gestures.
- The left side is the right side mirrored, and reflections are fixed to the paint.
