enum BuildVariant {
    #if OFFLINE
    static let isOffline = true
    static let displayName = "SnipSpot2 Offline"
    #else
    static let isOffline = false
    static let displayName = "SnipSpot2"
    #endif
}
