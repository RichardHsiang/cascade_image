import Foundation
import Combine

final class WorkflowEngine: ObservableObject {
    private var availableModels: [String] = []

    func loadAvailableModels(from bridge: ComfyUIBridge) async throws {
        let url = URL(string: "\(bridge.baseURL)/models/checkpoints")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        let (data, _) = try await URLSession.shared.data(for: request)
        if let models = try? JSONSerialization.jsonObject(with: data) as? [String], !models.isEmpty {
            availableModels = models
        }
    }

    private func selectModel() -> String? {
        if !availableModels.isEmpty {
            let prioritized = availableModels.filter {
                !$0.contains(" ") && !$0.contains("Chinese") && !$0.contains("工业") && !$0.contains("动漫")
            }
            if !prioritized.isEmpty {
                return prioritized.first
            }
            return availableModels.first
        }
        let knownModels = [
            "majicmixRealistic_v7.safetensors",
            "sd_xl_base_1.0.safetensors"
        ]
        for m in knownModels {
            if FileManager.default.fileExists(atPath: "\(PathManager.shared.checkpointsPath.path)/\(m)") {
                return m
            }
        }
        return nil
    }

    func buildWorkflow(
        workflowType: WorkflowType,
        prompt: String,
        negativePrompt: String,
        width: Int,
        height: Int,
        seed: Int,
        steps: Int,
        cfg: Double,
        samplerName: String,
        scheduler: String,
        upscaleFactor: Double,
        sourceImageFilename: String?,
        inputImagePath: String?,
        customCheckpoint: String? = nil
    ) -> [String: Any] {
        switch workflowType {
        case .sd15:
            return buildSD15Workflow(
                prompt: prompt, negativePrompt: negativePrompt,
                width: width, height: height, seed: seed,
                steps: steps, cfg: cfg, samplerName: samplerName,
                scheduler: scheduler,
                customCheckpoint: customCheckpoint
            )
        case .upscaleFast:
            return buildUpscaleFastWorkflow(
                prompt: prompt,
                inputImagePath: inputImagePath,
                upscaleFactor: upscaleFactor,
                customCheckpoint: customCheckpoint
            )
        case .playground:
            return buildPlaygroundWorkflow(
                prompt: prompt,
                negativePrompt: negativePrompt,
                width: width,
                height: height,
                seed: seed,
                steps: steps,
                cfg: cfg,
                samplerName: samplerName,
                scheduler: scheduler
            )
        case .turbo:
            return buildTurboWorkflow(
                prompt: prompt,
                negativePrompt: negativePrompt,
                width: width,
                height: height,
                seed: seed,
                steps: steps,
                cfg: cfg,
                samplerName: samplerName,
                customCheckpoint: customCheckpoint
            )
        }
    }

    private func buildSD15Workflow(
        prompt: String,
        negativePrompt: String,
        width: Int,
        height: Int,
        seed: Int,
        steps: Int,
        cfg: Double,
        samplerName: String,
        scheduler: String,
        customCheckpoint: String? = nil
    ) -> [String: Any] {
        var workflow: [String: Any] = [:]

        let ckptName = customCheckpoint ?? resolveModelName(filename: "majicmixRealistic_v7.safetensors", category: "checkpoints")

        workflow["4"] = [
            "class_type": "CheckpointLoaderSimple",
            "inputs": ["ckpt_name": ckptName]
        ]

        workflow["6"] = [
            "class_type": "CLIPTextEncode",
            "inputs": [
                "text": prompt,
                "clip": ["4", 1]
            ]
        ]

        workflow["7"] = [
            "class_type": "CLIPTextEncode",
            "inputs": [
                "text": negativePrompt,
                "clip": ["4", 1]
            ]
        ]

        workflow["5"] = [
            "class_type": "EmptyLatentImage",
            "inputs": [
                "width": width,
                "height": height,
                "batch_size": 1
            ]
        ]

        workflow["3"] = [
            "class_type": "KSampler",
            "inputs": [
                "model": ["4", 0],
                "positive": ["6", 0],
                "negative": ["7", 0],
                "latent_image": ["5", 0],
                "seed": seed,
                "steps": steps,
                "cfg": cfg,
                "sampler_name": samplerName,
                "scheduler": scheduler,
                "denoise": 1.0
            ]
        ]

        workflow["8"] = [
            "class_type": "VAEDecode",
            "inputs": [
                "samples": ["3", 0],
                "vae": ["4", 2]
            ]
        ]

        workflow["9"] = [
            "class_type": "PreviewImage",
            "inputs": ["images": ["8", 0]]
        ]

        return workflow
    }

    private func buildUpscaleFastWorkflow(
        prompt: String,
        inputImagePath: String?,
        upscaleFactor: Double,
        customCheckpoint: String? = nil
    ) -> [String: Any] {
        var workflow: [String: Any] = [:]

        let imageFilename = inputImagePath ?? "image.png"
        let ckptName = customCheckpoint ?? resolveModelName(filename: "x4-upscaler-ema.safetensors", category: "checkpoints")

        workflow["6"] = [
            "class_type": "LoadImage",
            "inputs": ["image": imageFilename]
        ]

        workflow["1"] = [
            "class_type": "CheckpointLoaderSimple",
            "inputs": ["ckpt_name": ckptName]
        ]

        workflow["2"] = [
            "class_type": "CLIPTextEncode",
            "inputs": [
                "clip": ["1", 1],
                "text": prompt.isEmpty ? "" : prompt
            ]
        ]

        workflow["3"] = [
            "class_type": "ConditioningZeroOut",
            "inputs": ["conditioning": ["2", 0]]
        ]

        // SD_4XUpscale_Conditioning: inputs=[images, positive, negative], outputs=[positive, negative, latent]
        // widgets_values: [scale_ratio, noise_augmentation] - NO model output!
        workflow["4"] = [
            "class_type": "SD_4XUpscale_Conditioning",
            "inputs": [
                "images": ["6", 0],
                "positive": ["2", 0],
                "negative": ["3", 0],
                "scale_ratio": upscaleFactor,
                "noise_augmentation": 0.0
            ]
        ]

        // KSampler: model comes from CheckpointLoaderSimple directly (node 1), NOT from SD_4XUpscale!
        workflow["7"] = [
            "class_type": "KSampler",
            "inputs": [
                "model": ["1", 0],
                "positive": ["4", 0],
                "negative": ["4", 1],
                "latent_image": ["4", 2],
                "seed": 0,
                "steps": 1,
                "cfg": 0,
                "sampler_name": "euler_ancestral",
                "scheduler": "karras",
                "denoise": 1.0
            ]
        ]

        workflow["5"] = [
            "class_type": "VAEDecode",
            "inputs": [
                "samples": ["7", 0],
                "vae": ["1", 2]
            ]
        ]

        workflow["8"] = [
            "class_type": "PreviewImage",
            "inputs": ["images": ["5", 0]]
        ]

        return workflow
    }

    private func buildPlaygroundWorkflow(
        prompt: String,
        negativePrompt: String,
        width: Int,
        height: Int,
        seed: Int,
        steps: Int,
        cfg: Double,
        samplerName: String,
        scheduler: String
    ) -> [String: Any] {
        var workflow: [String: Any] = [:]

        let modelName = resolveModelName(filename: "sdxl 1.0/playground-v2.5-1024px-aesthetic.fp16.safetensors", category: "checkpoints")

        workflow["7"] = [
            "class_type": "CheckpointLoaderSimple",
            "inputs": ["ckpt_name": modelName]
        ]

        workflow["6"] = [
            "class_type": "ModelSamplingContinuousEDM",
            "inputs": [
                "model": ["7", 0],
                "sampling": "edm_playground_v2.5",
                "sigma_max": 120.0,
                "sigma_min": 0.002
            ]
        ]

        workflow["4"] = [
            "class_type": "EmptySD3LatentImage",
            "inputs": [
                "width": width,
                "height": height,
                "batch_size": 1
            ]
        ]

        workflow["5"] = [
            "class_type": "CLIPTextEncode",
            "inputs": [
                "text": negativePrompt.isEmpty ? "" : negativePrompt,
                "clip": ["7", 1]
            ]
        ]

        workflow["9"] = [
            "class_type": "CLIPTextEncode",
            "inputs": [
                "text": prompt,
                "clip": ["7", 1]
            ]
        ]

        workflow["8"] = [
            "class_type": "KSampler",
            "inputs": [
                "model": ["6", 0],
                "positive": ["9", 0],
                "negative": ["5", 0],
                "latent_image": ["4", 0],
                "seed": seed,
                "steps": max(steps, 10),
                "cfg": cfg,
                "sampler_name": samplerName,
                "scheduler": scheduler,
                "denoise": 1.0
            ]
        ]

        workflow["1"] = [
            "class_type": "VAEDecode",
            "inputs": [
                "samples": ["8", 0],
                "vae": ["7", 2]
            ]
        ]

        workflow["3"] = [
            "class_type": "PreviewImage",
            "inputs": ["images": ["1", 0]]
        ]

        return workflow
    }

    private func buildTurboWorkflow(
        prompt: String,
        negativePrompt: String,
        width: Int,
        height: Int,
        seed: Int,
        steps: Int,
        cfg: Double,
        samplerName: String,
        customCheckpoint: String? = nil
    ) -> [String: Any] {
        var workflow: [String: Any] = [:]

        let modelName = customCheckpoint ?? resolveModelName(filename: "photonium_v10.safetensors", category: "checkpoints")

        workflow["20"] = [
            "class_type": "CheckpointLoaderSimple",
            "inputs": ["ckpt_name": modelName]
        ]

        workflow["6"] = [
            "class_type": "CLIPTextEncode",
            "inputs": [
                "text": prompt,
                "clip": ["20", 1]
            ]
        ]

        workflow["7"] = [
            "class_type": "CLIPTextEncode",
            "inputs": [
                "text": negativePrompt.isEmpty ? "text, watermark" : negativePrompt,
                "clip": ["20", 1]
            ]
        ]

        workflow["5"] = [
            "class_type": "EmptyLatentImage",
            "inputs": [
                "width": width,
                "height": height,
                "batch_size": 1
            ]
        ]

        workflow["14"] = [
            "class_type": "KSamplerSelect",
            "inputs": [
                "sampler_name": samplerName
            ]
        ]

        workflow["22"] = [
            "class_type": "SDTurboScheduler",
            "inputs": [
                "model": ["20", 0],
                "steps": steps,
                "denoise": 1.0
            ]
        ]

        workflow["13"] = [
            "class_type": "SamplerCustom",
            "inputs": [
                "model": ["20", 0],
                "add_noise": true,
                "noise_seed": seed,
                "cfg": cfg,
                "positive": ["6", 0],
                "negative": ["7", 0],
                "sampler": ["14", 0],
                "sigmas": ["22", 0],
                "latent_image": ["5", 0]
            ]
        ]

        workflow["8"] = [
            "class_type": "VAEDecode",
            "inputs": [
                "samples": ["13", 0],
                "vae": ["20", 2]
            ]
        ]

        workflow["31"] = [
            "class_type": "PreviewImage",
            "inputs": ["images": ["8", 0]]
        ]

        return workflow
    }

    func getEditableParameters(for type: WorkflowType) -> [WorkflowParameter] {
        switch type {
        case .sd15:
            return [
                WorkflowParameter(id: "width", displayName: "宽度", type: .int,
                                defaultValue: AnyCodable(512), range: ParameterRange(min: 256, max: 1024, step: 64), group: "图像尺寸"),
                WorkflowParameter(id: "height", displayName: "高度", type: .int,
                                defaultValue: AnyCodable(512), range: ParameterRange(min: 256, max: 1024, step: 64), group: "图像尺寸"),
                WorkflowParameter(id: "steps", displayName: "步数", type: .int,
                                defaultValue: AnyCodable(20), range: ParameterRange(min: 1, max: 100, step: 1), group: "采样"),
                WorkflowParameter(id: "cfg", displayName: "CFG", type: .float,
                                defaultValue: AnyCodable(8.0), range: ParameterRange(min: 1.0, max: 20.0, step: 0.5), group: "采样"),
                WorkflowParameter(id: "samplerName", displayName: "采样器", type: .combo,
                                defaultValue: AnyCodable("dpmpp_2m"),
                                options: ["euler", "euler_ancestral", "dpmpp_2m", "dpmpp_2s_ancestral", "ddim"], group: "采样"),
                WorkflowParameter(id: "scheduler", displayName: "调度器", type: .combo,
                                defaultValue: AnyCodable("karras"),
                                options: ["normal", "karras", "exponential", "simple"], group: "采样"),
                WorkflowParameter(id: "negativePrompt", displayName: "负面提示词", type: .string,
                                defaultValue: AnyCodable("text, watermark"), group: "提示词"),
            ]
        case .upscaleFast:
            return [
                WorkflowParameter(id: "inputImage", displayName: "输入图像", type: .image,
                                defaultValue: AnyCodable(""), group: "输入"),
                WorkflowParameter(id: "upscaleFactor", displayName: "放大倍数", type: .float,
                                defaultValue: AnyCodable(4.0), range: ParameterRange(min: 2.0, max: 4.0, step: 0.5), group: "放大"),
            ]
        case .playground:
            return [
                WorkflowParameter(id: "width", displayName: "宽度", type: .int,
                                defaultValue: AnyCodable(1024), range: ParameterRange(min: 512, max: 1536, step: 64), group: "图像尺寸"),
                WorkflowParameter(id: "height", displayName: "高度", type: .int,
                                defaultValue: AnyCodable(1024), range: ParameterRange(min: 512, max: 1536, step: 64), group: "图像尺寸"),
                WorkflowParameter(id: "steps", displayName: "步数", type: .int,
                                defaultValue: AnyCodable(40), range: ParameterRange(min: 10, max: 100, step: 1), group: "采样"),
                WorkflowParameter(id: "cfg", displayName: "CFG", type: .float,
                                defaultValue: AnyCodable(2.0), range: ParameterRange(min: 1.0, max: 10.0, step: 0.5), group: "采样"),
                WorkflowParameter(id: "samplerName", displayName: "采样器", type: .combo,
                                defaultValue: AnyCodable("dpmpp_2m"),
                                options: ["euler", "euler_ancestral", "dpmpp_2m", "dpmpp_2s_ancestral", "ddim"], group: "采样"),
                WorkflowParameter(id: "scheduler", displayName: "调度器", type: .combo,
                                defaultValue: AnyCodable("simple"),
                                options: ["normal", "karras", "exponential", "simple"], group: "采样"),
                WorkflowParameter(id: "negativePrompt", displayName: "负面提示词", type: .string,
                                defaultValue: AnyCodable("worst quality, low quality"), group: "提示词"),
            ]
        case .turbo:
            return [
                WorkflowParameter(id: "width", displayName: "宽度", type: .int,
                                defaultValue: AnyCodable(512), range: ParameterRange(min: 256, max: 1024, step: 64), group: "图像尺寸"),
                WorkflowParameter(id: "height", displayName: "高度", type: .int,
                                defaultValue: AnyCodable(512), range: ParameterRange(min: 256, max: 1024, step: 64), group: "图像尺寸"),
                WorkflowParameter(id: "steps", displayName: "步数", type: .int,
                                defaultValue: AnyCodable(10), range: ParameterRange(min: 1, max: 10, step: 1), group: "采样"),
                WorkflowParameter(id: "cfg", displayName: "CFG", type: .float,
                                defaultValue: AnyCodable(6.0), range: ParameterRange(min: 1.0, max: 10.0, step: 0.5), group: "采样"),
                WorkflowParameter(id: "samplerName", displayName: "采样器", type: .combo,
                                defaultValue: AnyCodable("euler_ancestral"),
                                options: ["euler", "euler_ancestral", "dpmpp_2m", "dpmpp_2s_ancestral"], group: "采样"),
                WorkflowParameter(id: "negativePrompt", displayName: "负面提示词", type: .string,
                                defaultValue: AnyCodable("text, watermark"), group: "提示词"),
            ]
        }
    }

    func clearCache() {}

    private func resolveModelName(filename: String, category: String) -> String {
        let appModelPath = "\(ModelManager.modelBaseDirectory)/\(category)/\(filename)"
        if FileManager.default.fileExists(atPath: appModelPath) {
            return filename
        }

        let fm = FileManager.default
        let dirs = [
            "\(ModelManager.modelBaseDirectory)/\(category)",
        ]

        for dir in dirs {
            if let contents = try? fm.contentsOfDirectory(atPath: dir) {
                for item in contents {
                    if item.contains(filename) || item == filename {
                        return item
                    }
                    let subDir = "\(dir)/\(item)"
                    var isDir: ObjCBool = false
                    if fm.fileExists(atPath: subDir, isDirectory: &isDir), isDir.boolValue {
                        if let subContents = try? fm.contentsOfDirectory(atPath: subDir) {
                            for subItem in subContents {
                                if subItem == filename {
                                    return "\(item)/\(subItem)"
                                }
                            }
                        }
                    }
                }
            }
        }

        return filename
    }
}
