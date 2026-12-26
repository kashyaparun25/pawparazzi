<div align="center">
  <img src="docs/banner.png" alt="Eight cats in different coats, one of them dressed as a detective" />
  <h1>Pawparazzi</h1>
  <p><strong>A tiny cat that follows your cursor everywhere and won't leave you alone.</strong></p>
</div>

I wanted a cat on my screen, so I made one. It runs after your mouse, gets bored, plays with yarn and falls asleep next to whatever you're working on. You can also pick it up and throw it. It lands on its feet, obviously.

Nearly all of it is written in [Blood](https://github.com/anomalyco/blood), and the Mac download is under 1 MB.

## Pick it up

![The cat being carried by the scruff, swung around and thrown](docs/pickup.gif)

Hold your pointer still over the cat, then drag. It dangles, swings and kicks if you keep it hanging. Let go mid-swing and off it goes. A quick click is a stroke, and you get hearts.

## Type something

![The cat typing on its own little keyboard beside the text](docs/typing.gif)

It runs over, sits down by your text and hammers away on its own little keyboard whenever you hit a key.

## Agent 00Paw

![The cat in a fedora and trench coat, patrolling the bottom of the screen](docs/agent.gif)

One switch and he's undercover. He gets a fedora, dark glasses, a trench coat and a pipe, then sneaks along the bottom of your screen, inspects your cursor with a magnifying glass, takes notes and moonwalks away. Rush at him and his cover is blown.

## And the rest

- Eight coats, plus any colour you like on the Mac
- A yarn ball with real physics that you can throw too
- It walks, sprints, stretches, grooms, kneads, rolls and naps
- Shake it too much and it gets dizzy
- On the Mac, scroll and it rolls into a ball
- Five toys on the Mac: yarn, mouse, feather, fish and laser
- It meows when it's been quiet for too long

On the Mac there's also a live cat in the menu bar. It watches your pointer and opens this:

<p>
  <img src="docs/panel.png" height="330" alt="The menu bar panel with coats, switches, toys, volume and size" />
  <img src="docs/studio.png" height="330" alt="The studio window, where every move can be played and slowed down" />
</p>

## Get it

Grab it from [Releases](https://github.com/kashyaparun25/pawparazzi/releases).

| | Needs | Then |
| --- | --- | --- |
| **Mac** | Apple Silicon, macOS 15+ | Drag it to Applications. The first time, macOS will block it because I don't pay Apple for a developer account. Go to System Settings > Privacy & Security and click Open Anyway. |
| **Linux** | X11, OpenGL 3.3, a compositor and GLFW (`sudo apt install libglfw3`) | Unpack it and run `./pawparazzi` |
| **Windows** | Windows 10 or 11, OpenGL 3.3 | Unzip it and run `pawparazzi.exe`. If SmartScreen complains, click More info, then Run anyway. |

The Mac is where I built this, so it gets the menu bar, the studio and all the settings. Linux and Windows are new and run the same cat. There you control it by pointing at it:

| Do this on the cat | What happens |
| --- | --- |
| Right-click | Next coat |
| Middle-click | Agent 00Paw on or off |
| Scroll | Bigger or smaller |
| Esc | Quit |

On Linux it needs X11, since Wayland doesn't tell apps where your cursor is.

## Is it watching me type?

No. It counts key presses so the paws can keep time, and looks up where your text cursor is so it knows where to sit. It never keeps which keys you press, it never reads your text, and there's no network code in it. On the Mac the text cursor part needs the Accessibility permission. Say no and the cat just sits on top of the window.

## Build it

Install [Blood](https://github.com/anomalyco/blood), then:

```sh
blood test
./build-mac.sh                 # Mac: makes dist/Pawparazzi.app and a DMG
blood build -o pawparazzi      # Linux: needs the GLFW, X11 and Xfixes dev packages
```

For Windows, copy the steps in [build.yml](.github/workflows/build.yml).

All the joints, springs and physics are Blood. The drawing is one shader, `cat.metal`, which `tools/glsl.sh` turns into the OpenGL version. `desktop.c` is the small bit that talks to Linux and Windows.

MIT licensed. Do what you want with it, just be nice to the cat.
