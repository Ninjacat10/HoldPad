import SwiftUI

/// Recent SDKs turn `@State` into a macro whose plugin ships only with the full Xcode. Naming the
/// property wrapper directly keeps the app buildable with just the Command Line Tools.
typealias LocalState = SwiftUI.State
