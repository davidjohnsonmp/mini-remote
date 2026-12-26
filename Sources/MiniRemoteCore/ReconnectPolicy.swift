import Foundation
import RoyalVNCKit

public enum ReconnectPolicy {
    public enum Decision: Equatable {
        /// The library occasionally generates a key one byte short and gives up before
        /// anything is sent. Trying again at once is safe and invisible.
        case retryNow
        case retry(after: TimeInterval)
        case stop
    }

    public static let maximumAttempts = 20

    /// - Parameters:
    ///   - wasConnected: whether this session has already shown the mini's screen.
    ///   - attempt: how many reconnections have been tried since it last worked.
    public static func decide(error: Error?, wasConnected: Bool, attempt: Int) -> Decision {
        if case VNCError.authentication(let reason)? = error as? VNCError {
            if case .ardAuthenticationFailed = reason, attempt < 5 { return .retryNow }
            // A rejected password is never retried: macOS blocks repeated failures.
            return .stop
        }
        guard wasConnected, attempt < maximumAttempts else { return .stop }
        return .retry(after: min(pow(2, Double(attempt)), 15))
    }

    public static func message(for error: Error?) -> String {
        guard let error else { return "The connection was closed." }
        if case VNCError.authentication(let reason)? = error as? VNCError {
            switch reason {
            case .securityHandshakingFailed:
                return "The mini refused the sign-in. Check the user name and password, and that this user is allowed under Screen Sharing on the mini."
            case .clientCouldNotDecideOnSecurityType, .serverOfferedNoAuthTypes:
                return "The mini did not offer Mac account sign-in. Check that Screen Sharing is on. After several wrong passwords, macOS also blocks sign-in for a while."
            default:
                break
            }
        }
        if case VNCError.connection(let reason)? = error as? VNCError, case .failed = reason {
            return "The mini did not answer. Check that it is on, awake, connected to Tailscale, and that Screen Sharing is switched on."
        }
        return error.localizedDescription
    }
}
