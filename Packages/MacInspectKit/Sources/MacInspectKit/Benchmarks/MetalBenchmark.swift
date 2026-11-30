import Foundation
import Metal

enum MetalBenchmark {
    static let elementCount = 1 << 20
    static let iterationsPerThread = 512
    static let dispatchesPerCommandBuffer = 4
    /// Four independent FMA chains per iteration, two FLOPs each.
    static let flopsPerIteration = 8.0
    static let kernelName = "macinspect_fma"

    static let kernelSource = """
    #include <metal_stdlib>
    using namespace metal;

    kernel void macinspect_fma(device float *data [[buffer(0)]],
                               constant uint &iterations [[buffer(1)]],
                               constant uint &count [[buffer(2)]],
                               uint gid [[thread_position_in_grid]]) {
        if (gid >= count) { return; }
        float a = data[gid];
        float b = 1.0f - a;
        float c = a * 0.5f;
        float d = b * 0.5f;
        for (uint i = 0; i < iterations; i++) {
            a = fma(a, 0.9999f, 0.0001f);
            b = fma(b, 0.9998f, 0.0002f);
            c = fma(c, 0.9997f, 0.0003f);
            d = fma(d, 0.9996f, 0.0004f);
        }
        data[gid] = a + b + c + d;
    }
    """

    /// CPU reference of the kernel for correctness verification.
    static func reference(initial: Float, iterations: Int) -> Float {
        var a = initial
        var b: Float = 1 - initial
        var c = initial * 0.5
        var d = b * 0.5
        for _ in 0..<iterations {
            a = Float(0.0001).addingProduct(a, 0.9999)
            b = Float(0.0002).addingProduct(b, 0.9998)
            c = Float(0.0003).addingProduct(c, 0.9997)
            d = Float(0.0004).addingProduct(d, 0.9996)
        }
        return a + b + c + d
    }

    static func initialValue(at index: Int) -> Float { Float(index % 4096) / 4096 }

    static func run(context: BenchContext) throws -> BenchmarkResult {
        let thermalStart = BenchThermal.current()
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw BenchmarkError.unsupported("Metal device unavailable")
        }
        let library: any MTLLibrary
        let pipeline: any MTLComputePipelineState
        do {
            library = try device.makeLibrary(source: kernelSource, options: nil)
            guard let function = library.makeFunction(name: kernelName) else {
                throw BenchmarkError.failed("Metal kernel function missing")
            }
            pipeline = try device.makeComputePipelineState(function: function)
        } catch let error as BenchmarkError {
            throw error
        } catch {
            throw BenchmarkError.failed("Metal kernel compilation failed: \(error.localizedDescription)")
        }
        guard let queue = device.makeCommandQueue(),
              let buffer = device.makeBuffer(length: elementCount * MemoryLayout<Float>.stride, options: .storageModeShared)
        else { throw BenchmarkError.failed("Could not allocate Metal resources") }

        let values = buffer.contents().bindMemory(to: Float.self, capacity: elementCount)
        for index in 0..<elementCount { values[index] = initialValue(at: index) }

        let width = max(1, min(256, pipeline.maxTotalThreadsPerThreadgroup))
        let groups = (elementCount + width - 1) / width

        func submit(dispatches: Int) throws {
            guard let commandBuffer = queue.makeCommandBuffer() else { throw BenchmarkError.failed("Could not create a Metal command buffer") }
            for _ in 0..<dispatches {
                guard let encoder = commandBuffer.makeComputeCommandEncoder() else { throw BenchmarkError.failed("Could not create a Metal encoder") }
                var iterations = UInt32(iterationsPerThread)
                var count = UInt32(elementCount)
                encoder.setComputePipelineState(pipeline)
                encoder.setBuffer(buffer, offset: 0, index: 0)
                encoder.setBytes(&iterations, length: MemoryLayout<UInt32>.size, index: 1)
                encoder.setBytes(&count, length: MemoryLayout<UInt32>.size, index: 2)
                encoder.dispatchThreadgroups(
                    MTLSize(width: groups, height: 1, depth: 1),
                    threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1)
                )
                encoder.endEncoding()
            }
            commandBuffer.commit()
            commandBuffer.waitUntilCompleted()
            if commandBuffer.status == .error {
                throw BenchmarkError.failed("Metal command failed: \(commandBuffer.error?.localizedDescription ?? "unknown error")")
            }
        }

        try submit(dispatches: 1)
        let checkIndices = [0, 1, 777, 2048, 4095, elementCount / 2 + 13, elementCount - 1]
        let mismatches = checkIndices.filter { index in
            let expected = reference(initial: initialValue(at: index), iterations: iterationsPerThread)
            let actual = values[index]
            return !actual.isFinite || abs(actual - expected) > max(1e-3, abs(expected) * 1e-3)
        }

        let flopsPerDispatch = Double(elementCount) * Double(iterationsPerThread) * flopsPerIteration
        var recorder = BenchRecorder()
        var flops: Double = 0
        while true {
            try context.checkCancelled()
            try submit(dispatches: dispatchesPerCommandBuffer)
            flops += flopsPerDispatch * Double(dispatchesPerCommandBuffer)
            let now = BenchClock.now()
            let elapsed = recorder.elapsed(at: now)
            recorder.update(totalUnits: flops, now: now)
            context.report(elapsed / context.duration)
            if elapsed >= context.duration || context.shouldStopForThermal() {
                recorder.finish(totalUnits: flops, now: now)
                break
            }
        }
        let elapsed = recorder.elapsed()
        let gflops = elapsed > 0 ? flops / elapsed / 1e9 : 0
        let workingSet = ByteCountFormatter.string(fromByteCount: Int64(clamping: device.recommendedMaxWorkingSetSize), countStyle: .memory)
        var notes: [String] = [
            mismatches.isEmpty
                ? "Metal correctness check passed"
                : "Metal correctness check FAILED (\(mismatches.count) of \(checkIndices.count) sampled values differ from the CPU reference)",
            "Device: \(device.name)",
            "Unified memory: \(device.hasUnifiedMemory ? "yes" : "no")",
            "Recommended max working set: \(workingSet)",
            "GFLOPS from FP32 fused multiply-add kernel (\(elementCount) threads x \(iterationsPerThread) iterations x 8 FLOPs)."
        ]
        if device.isLowPower { notes.append("Running on a low-power (integrated) GPU.") }
        context.report(1)
        return BenchmarkResult(
            kind: .gpuMetal, value: gflops, unit: "GFLOPS", durationSeconds: elapsed,
            samples: recorder.samples.map { $0 / 1e9 }, thermalStart: thermalStart, thermalEnd: BenchThermal.current(),
            notes: notes
        )
    }
}
