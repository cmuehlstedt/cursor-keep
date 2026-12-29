import Foundation
import Carbon

public enum LaunchContext {
    public static func isLogin(_ event: NSAppleEventDescriptor?) -> Bool {
        // Apple launch event: https://developer.apple.com/documentation/coreservices/1556410-launch_apple_event_constants/keyaelaunchedasloginitem
        event?.eventID == AEEventID(kAEOpenApplication) && event?.paramDescriptor(forKeyword:AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }
}
