// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

extension Bundle {
    // The packaged app carries its own copy in Contents/Resources. SwiftPM's
    // generated accessor may only check the app root and the build directory.
    static let noonResources: Bundle = Bundle.main
        .url(forResource: "Noon_NoonApp", withExtension: "bundle")
        .flatMap { Bundle(url: $0) } ?? Bundle.module
}
