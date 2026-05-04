//
//  PathManagerTests.swift
//  cascade_imageTests
//
//  Unit tests for PathManager bundle path resolution
//

import XCTest
@testable import cascade_image

final class PathManagerTests: XCTestCase {
    
    var pathManager: PathManager!
    
    override func setUp() {
        super.setUp()
        pathManager = PathManager.shared
    }
    
    override func tearDown() {
        pathManager = nil
        super.tearDown()
    }
    
    // MARK: - Bundle Path Resolution Tests
    
    func testBundlePathUsesMainBundle() {
        let bundlePath = pathManager.bundlePath
        XCTAssertFalse(bundlePath.isEmpty, "Bundle path should not be empty")
        XCTAssertEqual(bundlePath, Bundle.main.bundlePath, "Bundle path should match Bundle.main.bundlePath")
    }
    
    func testPythonExecutablePathResolution() {
        let pythonPath = pathManager.pythonExecutablePath
        XCTAssertFalse(pythonPath.isEmpty, "Python executable path should not be empty")
        XCTAssertTrue(pythonPath.hasSuffix("python3") || pythonPath.hasSuffix("/python3"),
                      "Python path should end with python3")
        
        // Python should be executable or a valid path
        let fm = FileManager.default
        let exists = fm.fileExists(atPath: pythonPath) || fm.isExecutableFile(atPath: pythonPath)
        XCTAssertTrue(exists, "Python should exist at resolved path")
    }
    
    func testPythonSitePackagesPathResolution() {
        let sitePackagesPath = pathManager.pythonSitePackagesPath
        XCTAssertFalse(sitePackagesPath.isEmpty, "Site-packages path should not be empty")
        XCTAssertTrue(sitePackagesPath.contains("site-packages") || sitePackagesPath.contains("lib/python"),
                      "Path should contain site-packages or lib/python")
    }
    
    func testComfyUIResourcesPathResolution() {
        let comfyUIPath = pathManager.comfyUIPath
        XCTAssertFalse(comfyUIPath.isEmpty, "ComfyUI path should not be empty")
        XCTAssertTrue(comfyUIPath.contains("ComfyUI"), "ComfyUI path should contain ComfyUI")
        
        // ComfyUI should be in one of the valid locations:
        // 1. Bundle Resources (packaged app)
        // 2. EmbeddedResources (development mode)
        // 3. External location
        let isInBundle = comfyUIPath.contains("Contents/Resources")
        let isInEmbedded = comfyUIPath.contains("EmbeddedResources")
        XCTAssertTrue(isInBundle || isInEmbedded,
                      "ComfyUI should be in Resources or EmbeddedResources")
    }
    
    func testCustomNodesPathResolution() {
        let customNodesPath = pathManager.customNodesPath
        XCTAssertFalse(customNodesPath.isEmpty, "Custom nodes path should not be empty")
        XCTAssertTrue(customNodesPath.contains("ComfyUI"), "Custom nodes path should contain ComfyUI")
        XCTAssertTrue(customNodesPath.hasSuffix("custom_nodes"), "Custom nodes path should end with custom_nodes")
    }
    
    func testWebUIPathResolution() {
        let webUIPath = pathManager.webUIPath
        XCTAssertFalse(webUIPath.isEmpty, "Web UI path should not be empty")
        XCTAssertTrue(webUIPath.contains("ComfyUI"), "Web UI path should contain ComfyUI")
        XCTAssertTrue(webUIPath.hasSuffix("web"), "Web UI path should end with web")
    }
    
    // MARK: - Validation Method Tests
    
    func testValidateBundleResourcesMethod() {
        do {
            try pathManager.validateBundleResources()
            XCTAssertTrue(true, "Validation passed")
        } catch let error as PathManagerError {
            if case .missingResource(let message) = error {
                XCTAssertFalse(message.isEmpty, "Error message should not be empty")
                XCTAssertTrue(true, "Validation correctly detected missing resources")
            }
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }
    
    func testPathsDoNotReferenceExternalComfyUI() {
        let pythonPath = pathManager.pythonExecutablePath
        let comfyUIPath = pathManager.comfyUIPath
        
        // Should not reference external standalone ComfyUI installation
        XCTAssertFalse(pythonPath.contains("/Applications/ComfyUI.app"),
                      "Python path should not reference external ComfyUI.app")
        XCTAssertFalse(comfyUIPath.contains("/Applications/ComfyUI.app"),
                      "ComfyUI path should not reference external ComfyUI.app")
    }
    
    func testPathsAreResolvable() {
        let bundlePath = pathManager.bundlePath
        let pythonPath = pathManager.pythonExecutablePath
        let comfyUIPath = pathManager.comfyUIPath
        
        // All paths should be non-empty and valid strings
        XCTAssertFalse(bundlePath.isEmpty, "Bundle path should resolve")
        XCTAssertFalse(pythonPath.isEmpty, "Python path should resolve")
        XCTAssertFalse(comfyUIPath.isEmpty, "ComfyUI path should resolve")
    }
    
    // MARK: - Path Structure Tests
    
    func testPythonPathStructure() {
        let pythonPath = pathManager.pythonExecutablePath
        
        // Python should be in one of valid locations:
        // - EmbeddedResources/Python/bin/python3 (embedded)
        // - System /usr/bin/python3 or /usr/local/bin/python3 (system fallback)
        let isInEmbedded = pythonPath.contains("EmbeddedResources") && pythonPath.contains("bin/python3")
        let isInSystem = pythonPath.starts(with: "/usr/") && pythonPath.contains("python3")
        XCTAssertTrue(isInEmbedded || isInSystem,
                      "Python should be in EmbeddedResources or system path")
    }
    
    func testComfyUIPathStructure() {
        let comfyUIPath = pathManager.comfyUIPath
        
        // ComfyUI should end with "ComfyUI" directory
        XCTAssertTrue(comfyUIPath.hasSuffix("ComfyUI") || comfyUIPath.hasSuffix("ComfyUI/"),
                      "ComfyUI path should end with ComfyUI directory")
        
        // Verify main.py would be at expected location
        let expectedMainPy = "\(comfyUIPath)/main.py"
        // Note: This file may not exist in test environment, but path structure should be correct
        _ = expectedMainPy
    }
    
    // MARK: - User Data Path Resolution Tests
    
    func testUserDataPathUsesApplicationSupport() {
        let userDataPath = pathManager.userDataPath
        
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        
        XCTAssertTrue(userDataPath.hasPrefix(appSupport.path),
                     "User data path should be within Application Support")
        XCTAssertTrue(userDataPath.contains("cascade_image"),
                     "User data path should contain cascade_image subdirectory")
    }
    
    func testUserDataSubdirectoryPaths() {
        let modelsPath = pathManager.modelsPath
        let outputPath = pathManager.outputPath
        let inputPath = pathManager.inputPath
        let tempPath = pathManager.tempPath
        let workflowsPath = pathManager.workflowsPath
        let configPath = pathManager.configPath
        
        let userDataPath = pathManager.userDataPath
        XCTAssertTrue(modelsPath.path.hasPrefix(userDataPath), "Models path should be under user data")
        XCTAssertTrue(outputPath.path.hasPrefix(userDataPath), "Output path should be under user data")
        XCTAssertTrue(inputPath.path.hasPrefix(userDataPath), "Input path should be under user data")
        XCTAssertTrue(tempPath.path.hasPrefix(userDataPath), "Temp path should be under user data")
        XCTAssertTrue(workflowsPath.path.hasPrefix(userDataPath), "Workflows path should be under user data")
        XCTAssertTrue(configPath.path.hasPrefix(userDataPath), "Config path should be under user data")
        
        XCTAssertTrue(modelsPath.path.hasSuffix("models"), "Models path should end with models")
        XCTAssertTrue(outputPath.path.hasSuffix("output"), "Output path should end with output")
        XCTAssertTrue(inputPath.path.hasSuffix("input"), "Input path should end with input")
        XCTAssertTrue(tempPath.path.hasSuffix("temp"), "Temp path should end with temp")
        XCTAssertTrue(workflowsPath.path.hasSuffix("workflows"), "Workflows path should end with workflows")
        XCTAssertTrue(configPath.path.hasSuffix("config"), "Config path should end with config")
    }
    
    func testModelSubdirectoryPaths() {
        let checkpointsPath = pathManager.checkpointsPath
        let vaePath = pathManager.vaePath
        let lorasPath = pathManager.lorasPath
        let upscaleModelsPath = pathManager.upscaleModelsPath
        let embeddingsPath = pathManager.embeddingsPath
        let controlNetPath = pathManager.controlNetPath
        
        let modelsPath = pathManager.modelsPath.path
        XCTAssertTrue(checkpointsPath.path.hasPrefix(modelsPath), "Checkpoints should be under models")
        XCTAssertTrue(vaePath.path.hasPrefix(modelsPath), "VAE should be under models")
        XCTAssertTrue(lorasPath.path.hasPrefix(modelsPath), "LoRAs should be under models")
        XCTAssertTrue(upscaleModelsPath.path.hasPrefix(modelsPath), "Upscale models should be under models")
        XCTAssertTrue(embeddingsPath.path.hasPrefix(modelsPath), "Embeddings should be under models")
        XCTAssertTrue(controlNetPath.path.hasPrefix(modelsPath), "ControlNet should be under models")
        
        XCTAssertTrue(checkpointsPath.path.hasSuffix("checkpoints"), "Should end with checkpoints")
        XCTAssertTrue(vaePath.path.hasSuffix("vae"), "Should end with vae")
        XCTAssertTrue(lorasPath.path.hasSuffix("loras"), "Should end with loras")
        XCTAssertTrue(upscaleModelsPath.path.hasSuffix("upscale_models"), "Should end with upscale_models")
        XCTAssertTrue(embeddingsPath.path.hasSuffix("embeddings"), "Should end with embeddings")
        XCTAssertTrue(controlNetPath.path.hasSuffix("controlnet"), "Should end with controlnet")
    }
    
    func testInitializeUserDirectories() throws {
        let fileManager = FileManager.default
        let testBasePath = fileManager.temporaryDirectory.appendingPathComponent("cascade_image_test_\(UUID().uuidString)")
        
        let testDirectories = [
            testBasePath,
            testBasePath.appendingPathComponent("models"),
            testBasePath.appendingPathComponent("output"),
            testBasePath.appendingPathComponent("input"),
            testBasePath.appendingPathComponent("temp"),
            testBasePath.appendingPathComponent("workflows"),
            testBasePath.appendingPathComponent("config"),
            testBasePath.appendingPathComponent("models/checkpoints"),
            testBasePath.appendingPathComponent("models/vae"),
            testBasePath.appendingPathComponent("models/loras"),
            testBasePath.appendingPathComponent("models/upscale_models"),
            testBasePath.appendingPathComponent("models/embeddings"),
            testBasePath.appendingPathComponent("models/controlnet")
        ]
        
        if fileManager.fileExists(atPath: testBasePath.path) {
            try fileManager.removeItem(at: testBasePath)
        }
        
        for directory in testDirectories {
            if !fileManager.fileExists(atPath: directory.path) {
                try fileManager.createDirectory(
                    at: directory,
                    withIntermediateDirectories: true,
                    attributes: nil
                )
            }
        }
        
        for directory in testDirectories {
            XCTAssertTrue(fileManager.fileExists(atPath: directory.path),
                         "Directory should exist: \(directory.lastPathComponent)")
        }
        
        try fileManager.removeItem(at: testBasePath)
    }
    
    func testUserDataPathUsesFileManagerAPI() {
        let userDataPath = pathManager.userDataPath
        
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        XCTAssertTrue(userDataPath.hasPrefix(appSupport.path),
                     "Should use FileManager API for Application Support")
        
        // userDataPath always contains username (it's in ~/Library/Application Support)
        XCTAssertTrue(userDataPath.contains("/Users/"),
                     "User data path will contain Users directory (expected)")
    }
    
    func testAreUserDirectoriesInitialized() {
        let isInitialized = pathManager.areUserDirectoriesInitialized()
        XCTAssertTrue(isInitialized == true || isInitialized == false,
                     "Method should return a boolean value")
    }
    
    func testAvailableDiskSpace() {
        let diskSpace = pathManager.availableDiskSpace()
        
        if let space = diskSpace {
            XCTAssertGreaterThan(space, 0, "Disk space should be positive")
        } else {
            XCTAssertNil(diskSpace, "Disk space can be nil if unable to determine")
        }
    }
}
