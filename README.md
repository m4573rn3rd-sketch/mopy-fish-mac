# MOPy Fish for macOS (Swift)

A native Swift / SwiftUI macOS rebuild of the classic 1997 **MOPy Fish** virtual Parrot Fish pet (*Piscenus Mopei Floataneus*), powered by the original 662 photographed Parrot Fish animation frames, `mopyfish.dat` `REALsync` 33-clip state graph, tank graphics, and bubbling aquarium audio.

## Open, Build & Test in Xcode

1. Open `MopyFish.xcodeproj` in Xcode (`open ~/Code/mopy-fish-mac/MopyFish.xcodeproj`).
2. Press **Run (`⌘R`)** to launch `MopyFish.app`.
3. Press **Test (`⌘U`)** to run the `MopyFishTests` XCTest suite.

## Features
- **Custom 60 FPS Apple Metal GPU Renderer** (`AquariumShaders.metal` + `MetalAquariumView.swift`) — animated underwater god rays & caustics, dual-frame 60 FPS temporal blending, moonlit Nap Time lighting, water cleanliness tinting, interactive click ripples, and GPU-instanced bubbles, food flakes, and SDF hearts
- **Authentic 662-frame GIMP-Enhanced `REALsync` Engine** (`MopyDataParser.swift` + `MopyFishBrain.swift`) — 400×400 NoHalo-upscaled frames with shortest-path BFS bridge routing and active food-chasing behavior
- **Full Tamagotchi Virtual Pet Care** (inspired by Play Land):
  - **Vitals & Status Reports:** Food, Energy, Mood, Health, Tank Cleanliness, and Age (`Hours`)
  - **Actions:** Interactive **Feed (`⌘F`)**, **Play (`⌘P`)**, **Sleep / Nap Time (`⌘L`)**, and **Next Hour (`⌘H`)**
  - **Adopt & Switch Multiple Pets (`⌘T`):** Playful Parrot, Chill Parrot, and Foodie Parrot personalities with persistent multi-pet save/load
- **In-App Aquarium Store (`⌘B`):** Spend MOPy Points on tank decor (**Lava Rock & Plant**, **Air Stone & Bubbles**, **Thermometer & Heater**, **Coral Sea Shell**, **Sunken Treasure Chest**) and supplies (**Special Heart Food**, **Fish Vitamins**, **Water Purifier**)
- **Original 1997 Guide:** Built-in manual reader parsed directly from the original `INFO1` resource

## Developer
Brandon McClain (<m4573rn3rd@gmail.com>)
