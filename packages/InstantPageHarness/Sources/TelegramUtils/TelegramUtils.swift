public struct LinkHooks { public static var shared = LinkHooks(); public var openExternalLink: (String, Bool) -> Void = { _, _ in } }
