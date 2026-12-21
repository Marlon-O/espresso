import Testing
@testable import EspressoCore

@Test func versionIsSet() { #expect(!espressoVersion.isEmpty) }
