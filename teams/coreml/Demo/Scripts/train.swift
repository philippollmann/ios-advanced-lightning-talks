#!/usr/bin/env swift
// Trains RPSDetector.mlmodel with the CreateML framework (macOS only).
// This is a convenience. The documented path is the Create ML app (see README).
//
// Run from the Demo/ folder:
//
//     swift Scripts/train.swift                    # train with the default iterations
//     swift Scripts/train.swift --iterations 2000  # set the number of iterations
//     swift Scripts/train.swift --labels-only      # only print the label names in the dataset
//
// Options:
//     --data <folder>   folder with train/ valid/ test/ (default: TrainingData)
//     --output <file>   where to write the model (default: BeatTheiPhone/Model/RPSDetector.mlmodel)
//
// Expects the Roboflow "CreateML" export: every split folder holds the images and one
// `_annotations.createml.json` with pixel boxes (center x/y, width, height, origin top-left).

import CreateML
import Foundation

// MARK: Arguments

func value(after flag: String) -> String? {
    let args = CommandLine.arguments
    guard let index = args.firstIndex(of: flag), index + 1 < args.count else { return nil }
    return args[index + 1]
}

let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let dataURL = URL(fileURLWithPath: value(after: "--data") ?? "TrainingData", relativeTo: cwd)
let outputURL = URL(fileURLWithPath: value(after: "--output") ?? "BeatTheiPhone/Model/RPSDetector.mlmodel", relativeTo: cwd)
let iterations = value(after: "--iterations").flatMap(Int.init)
let labelsOnly = CommandLine.arguments.contains("--labels-only")

let trainURL = dataURL.appendingPathComponent("train", isDirectory: true)
let validURL = dataURL.appendingPathComponent("valid", isDirectory: true)
let testURL = dataURL.appendingPathComponent("test", isDirectory: true)

for url in [trainURL, validURL, testURL] where !FileManager.default.fileExists(atPath: url.path) {
    print("Missing folder: \(url.path)")
    print("Download the dataset (format: CreateML) and unzip it to Demo/TrainingData/. See README.")
    exit(1)
}

// MARK: Label names (to paste into Move.swift)

struct AnnotatedImage: Decodable {
    struct Annotation: Decodable { let label: String }
    let annotations: [Annotation]
}

func labelCounts(in folder: URL) -> [String: Int] {
    let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    var counts: [String: Int] = [:]
    for file in files where file.pathExtension.lowercased() == "json" {
        guard let data = try? Data(contentsOf: file),
              let images = try? JSONDecoder().decode([AnnotatedImage].self, from: data) else {
            print("Could not read \(file.lastPathComponent)")
            continue
        }
        for annotation in images.flatMap(\.annotations) {
            counts[annotation.label, default: 0] += 1
        }
    }
    return counts
}

for (name, url) in [("train", trainURL), ("valid", validURL), ("test", testURL)] {
    let counts = labelCounts(in: url)
    let summary = counts.keys.sorted().map { "\"\($0)\": \(counts[$0]!)" }.joined(separator: ", ")
    print("\(name): \(summary)")
}
if labelsOnly { exit(0) }

// MARK: Training

let annotationType = MLObjectDetector.AnnotationType.boundingBox(units: .pixel, origin: .topLeft, anchor: .center)
let parameters = MLObjectDetector.ModelParameters(
    validation: .dataSource(.directoryWithImagesAndJsonAnnotation(at: validURL)),
    batchSize: nil,
    maxIterations: iterations, // nil = Create ML's default
    algorithm: .transferLearning(.objectPrint(revision: 1))
)

print("Training (transfer learning)… this takes a while.")
let start = Date()
let detector = try MLObjectDetector(
    trainingData: .directoryWithImagesAndJsonAnnotation(at: trainURL),
    parameters: parameters,
    annotationType: annotationType
)
print(String(format: "Trained in %.0f s", Date().timeIntervalSince(start)))

func report(_ name: String, _ metrics: MLObjectDetectorMetrics) {
    guard metrics.isValid else {
        print("\(name): no metrics (\(metrics.error.map(String.init(describing:)) ?? "unknown error"))")
        return
    }
    print(String(format: "%@ mAP@50: %.1f %%   mAP@varied IoU: %.1f %%",
                 name, metrics.meanAveragePrecision.IoU50 * 100, metrics.meanAveragePrecision.variedIoU * 100))
}
report("Training  ", detector.trainingMetrics)
report("Validation", detector.validationMetrics)
report("Testing   ", detector.evaluation(on: .directoryWithImagesAndJsonAnnotation(at: testURL)))

// MARK: Export

try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try detector.write(to: outputURL, metadata: MLModelMetadata(
    author: "Core ML lightning talk",
    shortDescription: "Finds a hand and classifies it as rock, paper or scissors.",
    license: "Dataset: Roboflow Universe rock-paper-scissors-sxsw v14",
    version: "1"
))
print("Wrote \(outputURL.path)")
