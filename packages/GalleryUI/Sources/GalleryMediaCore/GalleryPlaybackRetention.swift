
public enum GalleryPlaybackReleaseDecision: Equatable {
    case release
    case releaseWhenHidden
    case keep
}

public func galleryPlaybackReleaseDecision(isLoaded: Bool, isReleased: Bool, isAppeared: Bool, isPictureInPicture: Bool, isFullscreen: Bool) -> GalleryPlaybackReleaseDecision {
    guard isLoaded, !isReleased, !isPictureInPicture, !isFullscreen else { return .keep }
    return isAppeared ? .releaseWhenHidden : .release
}

public func galleryPlaybackResumeTimestamp(timestamp: Double, duration: Double) -> Double {
    guard timestamp.isFinite, duration.isFinite, timestamp > 0 else { return 0 }
    return duration > 0 && timestamp >= duration - galleryPlaybackEndTolerance ? 0 : timestamp
}

public let galleryPlaybackEndTolerance: Double = 0.5

public enum GalleryPlaybackStoredPosition: Equatable {
    case keep
    case clear
    case save(Double)
}

public func galleryPlaybackStoredPosition(timestamp: Double, duration: Double, isPlaying: Bool) -> GalleryPlaybackStoredPosition {
    guard duration >= 10 else { return .keep }
    if timestamp >= duration - 5 { return .clear }
    return isPlaying ? .save(timestamp) : .keep
}

public final class GalleryPlaybackRetention {
    public private(set) var resumeTimestamp: Double?
    public private(set) var isAppeared: Bool = false
    private var releaseWhenHidden: Bool = false

    public var isReleased: Bool { resumeTimestamp != nil }

    public init() {}

    public func requestRelease(isLoaded: Bool, isPictureInPicture: Bool, isFullscreen: Bool, position: () -> (timestamp: Double, duration: Double), release: () -> Void) {
        switch galleryPlaybackReleaseDecision(isLoaded: isLoaded, isReleased: isReleased, isAppeared: isAppeared, isPictureInPicture: isPictureInPicture, isFullscreen: isFullscreen) {
        case .release:
            let current = position()
            resumeTimestamp = galleryPlaybackResumeTimestamp(timestamp: current.timestamp, duration: current.duration)
            releaseWhenHidden = false
            release()
        case .releaseWhenHidden:
            releaseWhenHidden = true
        case .keep:
            break
        }
    }

    public func appeared() {
        isAppeared = true
        releaseWhenHidden = false
    }

    public func disappeared() -> Bool {
        isAppeared = false
        let pending = releaseWhenHidden
        releaseWhenHidden = false
        return pending
    }

    public func cancelPendingRelease() { releaseWhenHidden = false }

    public func restore() -> Double? {
        defer { resumeTimestamp = nil }
        return resumeTimestamp
    }
}
