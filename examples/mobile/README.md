# mobile

| Example        | What it shows                                                                                                                                                                           |
| -------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `touch_garden` | One finger turns the camera, two zoom, and a button plants flowers; panels keep clear of the notch, the text field brings up the keyboard, and everything rests while the phone sleeps. |

`main.blood` starts it on a desktop, where the mouse is the first finger.
`phone.blood` is the entry of a phone, where SDL calls the exported `SDL_main`.

```sh
just ship mobile "" android
just ship mobile "" ios-simulator
```
