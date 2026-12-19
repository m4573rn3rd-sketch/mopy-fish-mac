# MOPy Fish for macOS (Swift)

A native Swift / SwiftUI macOS rebuild of the classic 1997 **MOPy Fish** virtual Parrot Fish pet (*Piscenus Mopei Floataneus*), powered by the original 662 photographed Parrot Fish animation frames, `mopyfish.dat` `REALsync` 33-clip state graph, tank graphics, and bubbling aquarium audio.

## Open, Build & Test in Xcode

1. Open `MopyFish.xcodeproj` in Xcode (`open ~/Code/mopy-fish-mac/MopyFish.xcodeproj`).
2. Press **Run (`⌘R`)** to launch `MopyFish.app`.
3. Press **Test (`⌘U`)** to run the `MopyFishTests` XCTest suite.

## Features
- **Custom 60 FPS Apple Metal GPU Renderer** (`AquariumShaders.metal` + `MetalAquariumView.swift`) — animated underwater god rays & caustics, smooth black-background chromakey with caustic highlights across the Parrot Fish's scales, interactive water-refraction click ripples, mood/temperature color grading, and GPU-instanced micro-bubbles, food flakes, and SDF hearts
- **Authentic 662-frame `REALsync` Animation Engine** (`MopyDataParser.swift` + `MopyFishBrain.swift`) directly parsing the 33 clips and seamless frame-to-frame transitions from `mopyfish.dat`
- **Virtual Pet AI & Persistence:** Feeding (`⌘F`), mood & SFA (Serious Fish Attitude), click-to-play vs. click-to-startle, heater & thermometer (`70°F–75°F` ideal), and Bring Fish to Life recovery
- **Classic MOPy Points & Accessories:** Rock & Plant (`800 pts`), Animated Air Bubbles + Original WAV Sound (`1600 pts`), Thermometer & Heater (`2400 pts`), and Special Heart Food (`3200 pts`), plus an instant "Unlock All" toggle in Settings
- **Original 1997 Guide:** Built-in manual reader (`⌘I`) parsed directly from the original `INFO1` resource

## Developer
Brandon McClain (<m4573rn3rd@gmail.com>)
