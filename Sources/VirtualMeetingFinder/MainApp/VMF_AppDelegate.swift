/*
 © Copyright 2024-2026, Little Green Viper Software Development LLC
 LICENSE:
 
 MIT License
 
 Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation
 files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy,
 modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the
 Software is furnished to do so, subject to the following conditions:
 
 The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
 
 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
 OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
 IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF
 CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
 */

import UIKit
import Intents
import SwiftBMLSDK
import RVS_Generic_Swift_Toolbox

/* ###################################################################################################################################### */
// MARK: - Main App Delegate -
/* ###################################################################################################################################### */
/**
 The app entry point and shared access to meeting data, local preferences, and URL/alert helpers.
 ``VMF_SceneDelegate`` manages the window, startup cover, and incoming meeting links.
 */
@main
class VMF_AppDelegate: UIResponder {
     /// Enables presentation overrides for simulator and Mac Catalyst screenshot builds.
     static var isScreenshot: Bool {
          #if VMF_SCREENSHOTS && (targetEnvironment(simulator) || targetEnvironment(macCatalyst))
          return true
          #else
          return false
          #endif
     }

     /// Applies screenshot-only SDK overrides before the app begins loading meetings.
     override init() {
          super.init()
          if Self.isScreenshot {
               // Ask SwiftBMLSDK to expose recognized meeting apps without installation checks.
               setenv("SKIP_CANOPEN", "1", 1)
          }
     }

     /* ################################################################## */
     /**
      This is our query instance. It returns a new query instance, freshly initialized to the Root Server, every time it's called.
      */
     private class var _queryInstance: SwiftBMLSDK_Query? {
          guard let bundleURIString = Bundle.main.rootServerURI,
                let rootURI = URL(string: bundleURIString)
          else { return nil }
          
          return SwiftBMLSDK_Query(serverBaseURI: rootURI)
     }
     
     /* ################################################################## */
     /**
      The number of seconds that we put aside for fetching the data.
      */
     private static let _fetchTimeoutInSeconds = TimeInterval(30)
     
     /* ################################################################## */
     /**
      Callers waiting for the current download. Accessed only on the main queue.
      */
     private static var _meetingLoadCompletions: [(SwiftBMLSDK_MeetingLocalTimezoneCollection?) -> Void] = []
     
     /* ################################################################## */
     /**
      This is set to the open meeting, if we have one we are looking at.
      */
     static var openMeeting: VMF_MeetingInspectorViewController?
     
     /* ################################################################## */
     /**
      This is set to the Main Screen controller
      */
     static var mainScreenController: VMF_MainViewController?
     
     /* ################################################################## */
     /**
      The shared in-memory meeting collection. Screens derive their displayed lists from it.
      */
     static var virtualService: SwiftBMLSDK_MeetingLocalTimezoneCollection?
     
     /* ################################################################## */
     /**
      This is the singleton for the prefs.
      */
     static var prefs = VMF_Persistent_Prefs()
}

/* ###################################################################################################################################### */
// MARK: Static Functions
/* ###################################################################################################################################### */
extension VMF_AppDelegate {
     /* ################################################################## */
     /**
      Fetches all of the virtual meetings (hybrid and pure virtual).
      
      - parameter inCompletion: Called once on the main queue with the collection, or nil on failure.
      */
     class func findMeetings(completion inCompletion: @escaping (SwiftBMLSDK_MeetingLocalTimezoneCollection?) -> Void) {
          findMeetings(query: Self._queryInstance, timeout: Self._fetchTimeoutInSeconds, completion: inCompletion)
     }

     /// Coalesces concurrent requests and keeps the last usable collection if a refresh fails.
     /// The explicit query and timeout also allow offline regression checks.
     class func findMeetings(query inQuery: SwiftBMLSDK_Query?, timeout inTimeout: TimeInterval,
                            completion inCompletion: @escaping (SwiftBMLSDK_MeetingLocalTimezoneCollection?) -> Void) {
          DispatchQueue.main.async {
               Self._meetingLoadCompletions.append(inCompletion)
               guard Self._meetingLoadCompletions.count == 1 else { return }

               var didFinish = false
               var timeout: DispatchWorkItem?
               let finish: (SwiftBMLSDK_MeetingLocalTimezoneCollection?) -> Void = { collection in
                    guard !didFinish else { return }
                    didFinish = true
                    timeout?.cancel()
                    timeout = nil
                    let result = collection.flatMap { $0.meetings.isEmpty ? nil : $0 }
                    if let result {
                         Self.virtualService = result
                         VMF_WidgetBridge.publish(result)
                    }
                    let completions = Self._meetingLoadCompletions
                    Self._meetingLoadCompletions.removeAll()
                    completions.forEach { $0(result) }
               }

               guard let query = inQuery else { finish(nil); return }
               let timeoutWork = DispatchWorkItem { finish(nil) }
               timeout = timeoutWork
               DispatchQueue.main.asyncAfter(deadline: .now() + inTimeout, execute: timeoutWork)
               _ = SwiftBMLSDK_MeetingLocalTimezoneCollection(query: query) { collection in
                    DispatchQueue.main.async { finish(collection) }
               }
          }
     }
     
     /* ################################################################## */
     /**
      Displays the given message and title in an alert with an "OK" button.
      
      - parameter inHeader: a string to be displayed as the title of the alert. It is localized by this method.
      - parameter inMessage: a string to be displayed as the message of the alert. It is localized by this method.
      - parameter inPresentingViewController: The presenting controller. If nil, no alert is displayed.
      */
     class func displayAlert(header inHeader: String, message inMessage: String = "", presentedBy inPresentingViewController: UIViewController! = nil) {
          // This ensures that we are on the main thread.
          DispatchQueue.main.async {
               if let presentedBy = inPresentingViewController {
                    let alertController = UIAlertController(title: inHeader.localizedVariant, message: inMessage.localizedVariant, preferredStyle: .alert)
                    let okAction = UIAlertAction(title: "SLUG-OK-BUTTON-TEXT".localizedVariant, style: .cancel, handler: nil)
                    alertController.addAction(okAction)
                    presentedBy.present(alertController, animated: true, completion: nil)
               }
          }
     }
     
     /* ################################################################## */
     /**
      Quick access to the app delegate object.
      */
     class var appDelegateInstance: VMF_AppDelegate? { UIApplication.shared.delegate as? VMF_AppDelegate }
}

/* ###################################################################################################################################### */
// MARK: Instance Methods
/* ###################################################################################################################################### */
extension VMF_AppDelegate {
     /* ################################################################## */
     /**
      This opens our app settings, with the permissions shown. It is ObjC, so it can be directly referenced from a callback.
      
      The sender is ignored.
      */
     @objc dynamic func openMainSettings(_: Any! = nil) {
         guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
         Self.open(url: url)
     }
}

/* ###################################################################################################################################### */
// MARK: UIApplicationDelegate Conformance
/* ###################################################################################################################################### */
extension VMF_AppDelegate: UIApplicationDelegate {
     /* ################################################################## */
     /**
      This opens a URL.
      
      - parameter inURL: The URL to open.
      - parameter inOptions: The URLoptions.
      - parameter inClosure: The closure to be executed, upon completion of the open. It has one parameter, a Boolean, that is true, if the open was successful. This is always called in the main thread.
      */
     class func open(url inURL: URL, options inOptions: [UIApplication.OpenExternalURLOptionsKey: Any] = [:], completionHandler inClosure: ((Bool) -> Void)? = nil) {
          UIApplication.shared.open(inURL, options: inOptions, completionHandler: inClosure)
     }
     
     /* ################################################################## */
     /**
      Called when the app has set itself up, and is about to start.
      
      - parameter inApplication: The application (ignored)
      - parameter didFinishLaunchingWithOptions: Launch options (also ignored).
      - returns: True (always).
      */
     func application(_ inApplication: UIApplication, didFinishLaunchingWithOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
          VMF_WidgetBridge.preferencesChanged(Self.prefs)
          return true
     }
     
     /* ################################################################## */
     /**
      Called to deliver the scene configuration for the connection.
      
      - parameter inApplication: The application (ignored)
      - parameter inConnectingSceneSession: The session being connected.
      - parameter options: Launch options (also ignored).
      - returns: A new instance of a default configuration for the scene.
      */
     func application(_ inApplication: UIApplication, configurationForConnecting inConnectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
          UISceneConfiguration(name: "Default Configuration", sessionRole: inConnectingSceneSession.role)
     }
     
     /* ################################################################## */
     /**
      Fetch an intent handler for the app.
      
      - parameter inApplication: The application (unused).
      - parameter inIntent: The intent requesting a handler.
      - returns: Nil; this app does not provide a custom intent handler.
      */
     func application(_ inApplication: UIApplication, handlerFor inIntent: INIntent) -> Any? {
          nil
     }
}
