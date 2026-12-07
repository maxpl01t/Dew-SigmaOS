import XCTest
@testable import DewCore

/// Vectors from the HSLuv reference snapshot (`snapshot-rev4.json`, hsluv.org).
final class HSLuvTests: XCTestCase {
  private struct Vector {
    let hex: String
    let hsluv: (Double, Double, Double)
    let pastelSaturation: Double
  }

  private let vectors: [Vector] = [
    Vector(hex: "ff0000", hsluv: (12.177050630061776, 100.0000000000022, 53.23711559542933), pastelSaturation: 426.7467891831252),
    Vector(hex: "00ff00", hsluv: (127.71501294924047, 100.00000000000222, 87.73551910965973), pastelSaturation: 490.1453750637022),
    Vector(hex: "0000ff", hsluv: (265.8743202181779, 100.00000000000082, 32.30087290398002), pastelSaturation: 513.4126968442804),
    Vector(hex: "ffff00", hsluv: (85.87432021817473, 100.00000000007272, 97.13855934179674), pastelSaturation: 1784.2359183569076),
    Vector(hex: "ff00ff", hsluv: (307.7150129492436, 100.00000000000038, 60.322731354551294), pastelSaturation: 289.04278373048334),
    Vector(hex: "00ffff", hsluv: (192.17705063006116, 99.99999999999149, 91.11475231670507), pastelSaturation: 369.19053391705137),
    Vector(hex: "336699", hsluv: (246.942440261812, 78.45117445648185, 42.009163494482195), pastelSaturation: 156.131455895945),
    Vector(hex: "9933cc", hsluv: (287.477062230467, 84.21119140117801, 43.50755320057599), pastelSaturation: 288.43922350222107),
    Vector(hex: "cc6600", hsluv: (30.48278760313021, 100.00000000000236, 54.38806075900355), pastelSaturation: 229.94788000120496),
    Vector(hex: "1188ee", hsluv: (251.3448546547046, 98.3051827042817, 55.986659163847136), pastelSaturation: 226.18705383796026),
    Vector(hex: "ffcc99", hsluv: (48.46081966344643, 100.00000000000881, 85.37622490033489), pastelSaturation: 164.30070502679652),
    Vector(hex: "ffffff", hsluv: (0, 0, 100), pastelSaturation: 0),
    Vector(hex: "000000", hsluv: (0, 0, 0), pastelSaturation: 0),
  ]

  func testRGBToHSLuvMatchesSnapshot() {
    for v in vectors {
      let c = RGBA(hex: v.hex)!.hsluv
      XCTAssertEqual(c.hue, v.hsluv.0, accuracy: 0.01, v.hex)
      XCTAssertEqual(c.saturation, v.hsluv.1, accuracy: 0.01, v.hex)
      XCTAssertEqual(c.lightness, v.hsluv.2, accuracy: 0.01, v.hex)
    }
  }

  func testRGBToHPLuvMatchesSnapshot() {
    for v in vectors {
      let c = RGBA(hex: v.hex)!.hpluv
      XCTAssertEqual(c.hue, v.hsluv.0, accuracy: 0.01, v.hex)
      XCTAssertEqual(c.pastelSaturation, v.pastelSaturation, accuracy: 0.01, v.hex)
      XCTAssertEqual(c.lightness, v.hsluv.2, accuracy: 0.01, v.hex)
    }
  }

  func testHSLuvToRGBMatchesSnapshot() {
    for v in vectors {
      let rgb = RGBA(hsluv: HSLuvColor(hue: v.hsluv.0, saturation: v.hsluv.1, lightness: v.hsluv.2))
      XCTAssertEqual(rgb.hex, v.hex.uppercased(), v.hex)
    }
  }

  func testHPLuvRoundTrip() {
    for v in vectors {
      let original = RGBA(hex: v.hex)!
      let back = RGBA(hpluv: original.hpluv)
      XCTAssertEqual(back.r, original.r, accuracy: 1e-6, v.hex)
      XCTAssertEqual(back.g, original.g, accuracy: 1e-6, v.hex)
      XCTAssertEqual(back.b, original.b, accuracy: 1e-6, v.hex)
    }
  }
}
