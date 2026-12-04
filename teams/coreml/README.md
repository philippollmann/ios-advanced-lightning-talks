# Core ML

**Team:** Fabian Herndl, Lukas Mayrhuber, Elias Schagerl

**Slides:** [slides.pdf](slides.pdf)

## What is it?

Core ML runs trained machine-learning models directly on the iPhone: on the CPU, GPU and Neural Engine, with no server and no network. Create ML trains such models on a Mac, and Vision feeds them camera frames and photos.

## When would you use it?

- Recognizing things in the camera image in real time (hands, objects, text, poses), where a round trip to a server would be too slow
- Features that must work offline or must keep user data private (photos, health, audio never leave the device)
- Personalizing an app with a model you trained on your own data, without paying for a cloud ML service

## What the demo shows

**CoreML RPS**: you play rock, paper, scissors against the iPhone.

- An **object detector trained in Create ML** finds your hand in the camera image and classifies it as rock, paper or scissors. Transfer learning on 3,939 training photos, 21,000 iterations (about 4 hours on a MacBook), **91 % accuracy** on 186 test photos it never saw. The model is 7 MB.
- **Vision** runs the model on every camera frame (`VNCoreMLRequest`, `VNRecognizedObjectObservation`). The live preview draws a box with label and confidence around every hand it finds (an object detector finds all objects in an image, not just one), plus the inference time in ms. The game counts the most confident hand; other hands are drawn dashed.
- **Game mode:** 3, 2, 1, Shoot! The iPhone picks its move at random. The app keeps the most confident detection in the 0.6 s after "Shoot!" and shows the winner over the frozen frame.
- **Photo mode:** the same model on a picked photo. It's for the Simulator, and the backup plan if the stage lighting is bad.
- Everything runs on the device, so it works in airplane mode.

## How to run it

1. Open `Demo/BeatTheiPhone.xcodeproj`
2. Choose a real iPhone (scheme **BeatTheiPhone**). The Simulator builds and runs too, but only in photo mode, and the model fails there (see below).
3. Press Run (⌘R). Tests: ⌘U

**Needs:** Xcode 26 or later, iOS 18.0 or later, **a real iPhone** (camera, and the Create ML model doesn't run in the Simulator, see below). No API keys, no network, no packages.

- **Real iPhone:** camera mode. It starts with the front camera; the camera button in the top right switches to the back camera (between rounds). For a device build, select your team under *Signing & Capabilities* once (Xcode asks for that with every project).
- **Simulator:** it has no camera, so the app starts in **photo mode**. Drag a photo of a hand onto the Simulator window to add it to Photos, then tap *Pick a photo*. Note: a model trained with *Transfer Learning* fails in the Simulator with "Vision error: Could not create inference context" (see *What was hard?*). Use a real iPhone for that model.
- **The model** is in the repo: `Demo/BeatTheiPhone/Model/RPSDetector.mlmodel`. Xcode compiles it at build time and generates the `RPSDetector` class (click the model in Xcode to see its labels, preview and performance). If you delete it, the app still builds and shows "Model missing: add RPSDetector.mlmodel, see README".

## Retraining

The dataset is **not** in the repo: it needs a Roboflow account and is far over 50 MB. `Demo/TrainingData/` is git-ignored.

1. Download [rock-paper-scissors-sxsw, version 14](https://universe.roboflow.com/roboflow-58fyf/rock-paper-scissors-sxsw/dataset/14) from Roboflow Universe in the format **CreateML**.
2. Unzip it to `Demo/TrainingData/` so that it contains `train/`, `valid/` and `test/`.
3. Open the Create ML app (Xcode › Open Developer Tool › Create ML) › New Document › **Object Detector**.
4. Training data: `train/`, Validation: `valid/`, Testing: `test/`. Algorithm: **Transfer Learning**. The default iterations are fine to start with.
5. Train, check the *Evaluation* tab, then export as **`RPSDetector.mlmodel`** into `Demo/BeatTheiPhone/Model/`.

**Or use the script** (same model, from the terminal, run in `Demo/`):

```bash
swift Scripts/train.swift --labels-only      # print the label names in the dataset
swift Scripts/train.swift                    # train and write BeatTheiPhone/Model/RPSDetector.mlmodel
swift Scripts/train.swift --iterations 2000  # more iterations
```

## What was hard?

- **Transfer-learning models don't run in the Simulator.** Create ML's *Transfer Learning* builds Apple's system feature extractor into the model. In the iOS 27.2 Simulator, Vision fails with "Could not create inference context" (the extractor can't allocate its input buffer). The same model works on the Mac, and a *Full Network* (YOLO) model works in the Simulator too. So the app code is fine, and transfer-learning detectors need a real iPhone. We found this by training throwaway models on generated emoji images, because the real dataset needs a Roboflow login.
- **Box coordinates go through three coordinate systems.** Vision returns boxes normalized with the origin at the bottom-left, *in the rotated and mirrored image* we described with `.leftMirrored`. `layerRectConverted(fromMetadataOutputRect:)` expects coordinates in the *raw* camera buffer. In between you have to undo the orientation: for `.leftMirrored` (front camera) that is a transpose (swap x and y), for `.right` (back camera) a 90° turn back. It's unit-tested, and it still has to be checked on a device.
- **The project had to build before the model existed.** Xcode only generates the `RPSDetector` class when the `.mlmodel` is in the target. So we load `RPSDetector.mlmodelc` by name, and the generated-class one-liner from the slides only appears in a comment. Xcode's synchronized folders mean that dropping the model into `Model/` needs no project edits.
- **Swift 6 strict concurrency.** We reuse a single `VNCoreMLRequest` for every frame, guarded by a `Mutex` (with a `sending` parameter to satisfy region checking). `CVPixelBuffer` isn't `Sendable`, so Vision runs right on the camera's delegate queue, and only small `Sendable` structs (`Detection`) go to the main actor.
- **"No hand" vs. "Vision failed".** At first, both showed "Show your hand!", which hid the Simulator problem above. The result screen now shows the Vision error instead.

## Learn more

- [Core ML documentation](https://developer.apple.com/documentation/coreml)
- [Create ML: Building an object detector data source](https://developer.apple.com/documentation/createml/building-an-object-detector-data-source)
- [Vision: Recognizing objects in live capture](https://developer.apple.com/documentation/vision/recognizing-objects-in-live-capture)
- [Dataset on Roboflow Universe](https://universe.roboflow.com/roboflow-58fyf/rock-paper-scissors-sxsw/dataset/14)
