// Cuts the main subject (the car) out of a photo using Apple's Vision framework.
// Usage: swift art/cutout.swift <input.jpg> <output.png>
// Keeps only the largest foreground instance, crops to it, transparent background.
import AppKit
import CoreImage
import Vision

let args = CommandLine.arguments
guard args.count == 3 else {
    print("usage: cutout <input> <output.png>"); exit(1)
}
let input = URL(fileURLWithPath: args[1])
let output = URL(fileURLWithPath: args[2])

let handler = VNImageRequestHandler(url: input)
let request = VNGenerateForegroundInstanceMaskRequest()
try handler.perform([request])
guard let result = request.results?.first else {
    print("no foreground found"); exit(2)
}

// Pick the instance with the biggest mask area (the car, not a bush or a person).
var best: (Int, Int) = (0, -1) // (instance, pixel count)
for inst in result.allInstances {
    let mask = try result.generateScaledMaskForImage(forInstances: [inst], from: handler)
    CVPixelBufferLockBaseAddress(mask, .readOnly)
    let w = CVPixelBufferGetWidth(mask), h = CVPixelBufferGetHeight(mask)
    let row = CVPixelBufferGetBytesPerRow(mask)
    let base = CVPixelBufferGetBaseAddress(mask)!.assumingMemoryBound(to: Float32.self)
    var count = 0
    for y in stride(from: 0, to: h, by: 4) {
        let line = base + y * row / 4
        for x in stride(from: 0, to: w, by: 4) where line[x] > 0.5 { count += 1 }
    }
    CVPixelBufferUnlockBaseAddress(mask, .readOnly)
    print("instance \(inst): \(count)")
    if count > best.1 { best = (inst, count) }
}

let masked = try result.generateMaskedImage(
    ofInstances: IndexSet(integer: best.0), from: handler, croppedToInstancesExtent: true)
let ci = CIImage(cvPixelBuffer: masked)
let ctx = CIContext()
try ctx.writePNGRepresentation(
    of: ci, to: output, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
print("wrote \(output.path) \(Int(ci.extent.width))x\(Int(ci.extent.height))")
