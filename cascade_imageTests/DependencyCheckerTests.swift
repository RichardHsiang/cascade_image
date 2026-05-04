//
//  DependencyCheckerTests.swift
//  cascade_imageTests
//
//  Created by Kiro
//  Tests for DependencyChecker system compatibility and optional dependencies
//

import Testing
import Foundation
@testable import cascade_image

@MainActor
struct DependencyCheckerTests {

    @Test("Check dependencies overview")
    func testDependenciesCheck() async throws {
        let checker = DependencyChecker.shared

        checker.checkDependencies()

        // Verify optional dependencies are tracked
        #expect(checker.dependencies.count > 0)

        // Verify missing dependencies are identified
        let missing = checker.missingDependencies
        let installed = checker.dependencies.filter { $0.isInstalled }

        #expect(missing.count + installed.count == checker.dependencies.count)
    }

    @Test("Check Ollama optional dependency")
    func testOllamaDependency() async throws {
        let checker = DependencyChecker.shared
        checker.checkDependencies()

        let ollamaDep = checker.dependencies.first { $0.id == "ollama" }
        #expect(ollamaDep != nil)

        if let dep = ollamaDep {
            #expect(dep.name.contains("Ollama"))
            #expect(!dep.description.isEmpty)
            #expect(dep.autoInstallable == false)
        }
    }

    @Test("Check system compatibility validation")
    func testSystemCompatibilityCheck() async throws {
        let checker = DependencyChecker.shared
        checker.checkDependencies()

        // Should have checked system compatibility
        if !checker.isSystemCompatible {
            #expect(checker.systemCompatibilityMessage != nil)
        }
    }

    @Test("Check macOS version detection")
    func testMacOSVersionDetection() async throws {
        let checker = DependencyChecker.shared
        checker.checkDependencies()

        let osVersion = ProcessInfo.processInfo.operatingSystemVersion

        if osVersion.majorVersion >= 13 {
            // macOS 13+ should be compatible (13.5+)
            if osVersion.majorVersion > 13 || (osVersion.majorVersion == 13 && osVersion.minorVersion >= 5) {
                #expect(checker.isSystemCompatible == true)
            }
        }
    }

    @Test("Check diagnostic info generation")
    func testDiagnosticInfo() async throws {
        let checker = DependencyChecker.shared
        checker.checkDependencies()

        let diagnosticInfo = checker.getDiagnosticInfo()

        #expect(diagnosticInfo.contains("系统信息"))
        #expect(diagnosticInfo.contains("可选依赖"))
        #expect(diagnosticInfo.contains("Ollama"))
    }

    @Test("Check recheck functionality")
    func testRecheck() async throws {
        let checker = DependencyChecker.shared

        checker.checkDependencies()
        let initialMissing = checker.missingDependencies.count

        checker.recheck()
        // Recheck should produce same results
        #expect(checker.missingDependencies.count == initialMissing)
    }

    @Test("Check optional dependencies handling")
    func testOptionalDependencies() async throws {
        let checker = DependencyChecker.shared
        checker.checkDependencies()

        // Optional dependencies like Ollama should not affect system compatibility
        // Even if missing, the system should still be considered compatible
        if checker.isSystemCompatible {
            #expect(checker.systemCompatibilityMessage == nil)
        }
    }

    @Test("Check system info structure")
    func testSystemInfoStructure() async throws {
        let checker = DependencyChecker.shared
        let systemInfo = checker.getSystemInfo()

        #expect(!systemInfo.osVersion.isEmpty)
        #expect(!systemInfo.architecture.isEmpty)
        #expect(systemInfo.totalMemory > 0)
        #expect(systemInfo.availableDiskSpace >= 0)

        #expect(systemInfo.architecture == "arm64" || systemInfo.architecture == "x86_64")
    }

    @Test("Check architecture detection")
    func testArchitectureDetection() async throws {
        let checker = DependencyChecker.shared
        let systemInfo = checker.getSystemInfo()

        #expect(systemInfo.architecture == "arm64" || systemInfo.architecture == "x86_64")
    }

    @Test("Check memory detection")
    func testMemoryDetection() async throws {
        let checker = DependencyChecker.shared
        let systemInfo = checker.getSystemInfo()

        #expect(systemInfo.totalMemory > 0)
    }

    @Test("Check diagnostic info includes system info")
    func testDiagnosticInfoIncludesSystemInfo() async throws {
        let checker = DependencyChecker.shared
        checker.checkDependencies()

        let diagnosticInfo = checker.getDiagnosticInfo()

        #expect(diagnosticInfo.contains("系统信息"))
        #expect(diagnosticInfo.contains("操作系统"))
        #expect(diagnosticInfo.contains("架构"))
        #expect(diagnosticInfo.contains("内存"))
        #expect(diagnosticInfo.contains("可用磁盘空间"))
    }
}
