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
import EventKit
import MapKit
import CoreLocation
import SwiftBMLSDK
import RVS_Generic_Swift_Toolbox

/* ###################################################################################################################################### */
// MARK: - Meeting Inspector View Controller -
/* ###################################################################################################################################### */
/**
 Displays a meeting's local schedule, joining options, formats, and optional in-person location.
 Attendance is stored locally. The share sheet provides calendar, map, and Recovrr actions.
 */
class VMF_MeetingInspectorViewController: VMF_BaseViewController {
     /* ################################################################## */
     /**
      This is the font to use for the format item key.
      */
     private static let _formatKeyFont: UIFont? = .boldSystemFont(ofSize: 20)
     
     /* ################################################################## */
     /**
      This is the font to use for the format item name.
      */
     private static let _formatNameFont: UIFont? = .boldSystemFont(ofSize: 17)
     
     /* ################################################################## */
     /**
      This is the font to use for the format item description.
      */
     private static let _formatDescriptionFont: UIFont? = .italicSystemFont(ofSize: 15)
     
     /* ################################################################## */
     /**
      The duration of the open/close animation.
      */
     private static let _openingAnimationPeriodInSeconds = TimeInterval(0.25)
     
     /* ################################################################## */
     /**
      The width and height of the map
      */
     private static let _mapRegionSizeInDegrees = CLLocationDegrees(0.25)
     
     /* ################################################################## */
     /**
      This is how many display units wide, we make the format key column.
      */
     private static let _formatKeyWidth = CGFloat(50)
     
     /* ################################################################## */
     /**
      This is how many display units, vertically, will separate the top of a format item, with its predecessor.
      */
     private static let _formatSeparatorSpace = CGFloat(8)
     
     /* ################################################################## */
     /**
      This is how much "breathing room" we give stuff in a format item (display units).
      */
     private static let _formatInternalSeparatorSpace = CGFloat(4)
     
     /* ################################################################## */
     /**
      This is the height of the "Address" section of the in-person meeting display, when open.
      */
     private static let _addressSectionOpenHeight = CGFloat(100)
     
     /* ################################################################## */
     /**
      The image to use, for the bar button item, of a meeting that is selected for attendance.
      */
     private static let _checkedImage = UIImage(systemName: "checkmark.square.fill", withConfiguration: VMF_NavigationController.symbolConfiguration)
     
     /* ################################################################## */
     /**
      The image to use, for the bar button item, of a meeting that is not selected for attendance.
      */
     private static let _uncheckedImage = UIImage(systemName: "square", withConfiguration: VMF_NavigationController.symbolConfiguration)
     
     /* ################################################################## */
     /**
      The width cutoff for hiding the inspector title on standard layouts.
      */
     private static let _narrowNavigationBarWidth: CGFloat = 375

     /// Fits the localized title into the space between the navigation buttons.
     private let _navigationTitleLabel: UILabel = {
          let label = UILabel()
          label.font = VMF_NavigationController.titleFont
          label.textColor = VMF_NavigationController.accentColor
          label.textAlignment = .center
          label.baselineAdjustment = .alignCenters
          label.adjustsFontSizeToFitWidth = true
          label.minimumScaleFactor = 0.5
          label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
          label.accessibilityTraits.insert(.header)
          return label
     }()

     /// Gives the label the width UIKit allocates to the custom title view.
     private lazy var _navigationTitleView = UIStackView(arrangedSubviews: [_navigationTitleLabel])
     /// Remembers a bar width where the localized title could not fit at a readable size.
     private var _navigationTitleHiddenAtWidth: CGFloat?
     /// Intermediate rotation layouts must not be remembered as the final available space.
     private var _isTransitioningNavigationTitle = false

     /// The fixed-size checkbox inside the attendance button.
     private let _attendanceIndicator = UIImageView()

     /// Tracks whether Duo's status controls occupy part of the navigation bar.
     private var _usesCompactAttendanceLayout = false
     
     /* ################################################################## */
     /**
      Set to true, after our first layout. We use this to prevent unnecessary animation delays.
      */
     private var _openSezMe = false

     /* ################################################################## */
     /**
      This references our map height constraint. We use it for expanding and collapsing the map.
      */
     @IBOutlet weak var mapHeightConstraint: NSLayoutConstraint?
     
     /* ################################################################## */
     /**
      This references our in-person address height constraint. We use it for expanding and collapsing the map.
      */
     @IBOutlet weak var addressHeightConstraint: NSLayoutConstraint?

     /* ################################################################## */
     /**
      Set to true, to open the formats section.
      */
     var isFormatsOpen = false {
          didSet {
               updateDisclosureAccessibility()
               guard _openSezMe else {
                    formatContainerView?.isHidden = !isFormatsOpen
                    return
               }
               let imageRotation = isFormatsOpen ? Double.pi / 2 : 0
               view?.layoutIfNeeded()
               UIView.animate(withDuration: Self._openingAnimationPeriodInSeconds) {
                    self.formatHeaderDisclosureTriangle?.transform = CGAffineTransform(rotationAngle: CGFloat(imageRotation))
                    self.formatContainerView?.isHidden = !self.isFormatsOpen
                    self.view?.layoutIfNeeded()
               }
          }
     }
     
     /* ################################################################## */
     /**
      Set to true to reveal the in-person address and map.
      */
     var isLocationOpen = false {
          didSet {
               updateDisclosureAccessibility()
               guard _openSezMe else {
                    inPersonContainer?.isHidden = !isLocationOpen
                    locationMapView?.isHidden = !isLocationOpen
                    return
               }
               let imageRotation = isLocationOpen ? Double.pi / 2 : 0
               view?.layoutIfNeeded()
               if self.isLocationOpen {
                    self.locationMapView?.isHidden = false
                    self.inPersonContainer?.isHidden = false
               }
               UIView.animate(withDuration: Self._openingAnimationPeriodInSeconds, animations: {
                    self.inPersonDisclosureTriangle?.transform = CGAffineTransform(rotationAngle: CGFloat(imageRotation))
                    if !self.isLocationOpen {
                         self.addressHeightConstraint?.constant = 0
                         self.mapHeightConstraint?.constant = 0
                    } else if let mapView = self.locationMapView {
                         self.addressHeightConstraint?.constant = Self._addressSectionOpenHeight
                         self.mapHeightConstraint?.constant = mapView.bounds.size.width
                    }
                    
                    self.view?.layoutIfNeeded()
               }, completion: { _ in
                    self.locationMapView?.isHidden = !self.isLocationOpen
                    self.inPersonContainer?.isHidden = !self.isLocationOpen
               })
          }
     }
     
     /* ################################################################## */
     /**
      The meeting that this screen is displaying.
      */
     var meeting: MeetingInstance?
     
     /* ################################################################## */
     /**
      The controller that "owns" this instance.
      */
     var myController: (any VMF_EmbeddedTableControllerProtocol)?
     
     /* ################################################################## */
     /**
      This will allow us to add events to the Calendar, without leaving this app.
      */
     let eventStore = EKEventStore()
     
     /* ################################################################## */
     /**
      The label that displays the meeting name.
      */
     @IBOutlet weak var meetingNameLabel: UILabel?
     
     /* ################################################################## */
     /**
      The label that displays the meeting start time and weekday.
      */
     @IBOutlet weak var timeAndDayLabel: UILabel?
     
     /* ################################################################## */
     /**
      This label is displayed if the meeting is in progress.
      */
     @IBOutlet weak var inProgressLabel: UILabel?
     
     /* ################################################################## */
     /**
      The label that displays the meeting timezone.
      */
     @IBOutlet weak var timeZoneLabel: UILabel?
     
     /* ################################################################## */
     /**
      This contains any additional comments.
      */
     @IBOutlet weak var commentsTextView: UITextView?
     
     /* ################################################################## */
     /**
      This contains the tappable links.
      */
     @IBOutlet weak var linkContainer: UIView?
     
     /* ################################################################## */
     /**
      The vertical container for the phone button.
      */
     @IBOutlet weak var phoneButtonContainer: VMF_ActionView?
     
     /* ################################################################## */
     /**
      This is the phone in button's label.
      */
     @IBOutlet weak var phoneLabelButton: UILabel?
     
     /* ################################################################## */
     /**
      The vertical container for the globe button.
      */
     @IBOutlet weak var globeButtonContainer: VMF_ActionView?
     
     /* ################################################################## */
     /**
      This is the Web link button's label.
      */
     @IBOutlet weak var globeLabelButton: UILabel?
     
     /* ################################################################## */
     /**
      The vertical container for the video button.
      */
     @IBOutlet weak var videoButtonContainer: VMF_ActionView?
     
     /* ################################################################## */
     /**
      This is the video link button's label.
      */
     @IBOutlet weak var videoLabelButton: UILabel?
     
     /* ################################################################## */
     /**
      Contains any phone info that can't be turned into a URL.
      */
     @IBOutlet weak var phoneInfoTextView: UITextView?
     
     /* ################################################################## */
     /**
      This has any extra info for virtual meetings.
      */
     @IBOutlet weak var virtualExtraInfoTextView: UITextView?
     
     /* ################################################################## */
     /**
      This contains the header for the in-person location information.
      */
     @IBOutlet weak var inPersonHeader: VMF_ActionStackView?
     
     /* ################################################################## */
     /**
      This is the disclosure triangle for the in-person section.
      */
     @IBOutlet weak var inPersonDisclosureTriangle: UIImageView?
     
     /* ################################################################## */
     /**
      Contains the in-person meeting stuff.
      */
     @IBOutlet weak var inPersonContainer: UIStackView?
     
     /* ################################################################## */
     /**
      The heading for the in-person meeting stuff.
      */
     @IBOutlet weak var inPersonHeaderLabel: UILabel?
     
     /* ################################################################## */
     /**
      The text view that displays an address for in-person meetings.
      */
     @IBOutlet weak var inPersonAddressTextView: UITextView?
     
     /* ################################################################## */
     /**
      This has any extra info for in-person meetings.
      */
     @IBOutlet weak var inPersonExtraInfoLabel: UILabel?
     
     /* ################################################################## */
     /**
      The map view that displays the meeting location (if it has an in-person component).
      */
     @IBOutlet weak var locationMapView: MKMapView?
     
     /* ################################################################## */
     /**
      This contains the format header and disclosure triangle.
      */
     @IBOutlet weak var formatHeader: VMF_ActionStackView?
     
     /* ################################################################## */
     /**
      The heading for the format section.
      */
     @IBOutlet weak var formatHeaderLabel: UILabel?
     
     /* ################################################################## */
     /**
      The disclosure triangle for the format section.
      */
     @IBOutlet weak var formatHeaderDisclosureTriangle: UIImageView?
     
     /* ################################################################## */
     /**
      This contains individual formats.
      */
     @IBOutlet weak var formatContainerView: UIView?
     
     /* ################################################################## */
     /**
      The navbar button to mark attendance.
      */
     @IBOutlet weak var iAttendBarButton: UIBarButtonItem?
     
     /* ################################################################## */
     /**
      The navigation button that opens sharing and meeting actions.
      */
     @IBOutlet weak var actionBarButton: UIBarButtonItem?
     
     /* ################################################################## */
     /**
      The optional "Open in Recovrr" button.
      */
     @IBOutlet weak var openInRecovrrButton: UIButton?
}

/* ###################################################################################################################################### */
// MARK: Computed Properties
/* ###################################################################################################################################### */
extension VMF_MeetingInspectorViewController {
     /* ################################################################## */
     /**
      Creates a weekly recurring calendar event starting at the next occurrence.
      
      > NOTE: This sets the event in the meeting's native timezone. The calendar is responsible for converting the TZ.
      
      - returns: a new EKEvent for the meeting, or nil.
      */
     var attendanceEvent: EKEvent? {
         guard let meeting = meeting,
               let appURI = meeting.linkURL
         else { return nil }
         
         let nextStart = meeting.nextOccurrenceDateFast()
         let event = EKEvent(eventStore: eventStore)
         
         event.title = meeting.name
         event.timeZone = meeting.timeZone
         event.startDate = nextStart
         event.endDate = nextStart.addingTimeInterval(meeting.duration)
         event.url = appURI
         event.location = meeting.directAppURI?.absoluteString ?? appURI.absoluteString
         event.recurrenceRules = [
             EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil)
         ]
         
         var notes = [String]()
         
         if TimeZone.current.identifier != meeting.timeZone.identifier,
            let zoneName = meeting.timeZone.localizedName(for: meeting.timeZone.isDaylightSavingTime(for: nextStart) ? .daylightSaving : .standard, locale: .current),
            !zoneName.isEmpty {
             let formatter = DateFormatter()
             formatter.locale = .current
             formatter.timeZone = meeting.timeZone
             formatter.dateStyle = .none
             formatter.timeStyle = .short
             
             let nativeTimeString = formatter.string(from: nextStart)
             notes.append(
                 String(
                     format: "SLUG-TIMEZONE-FORMAT".localizedVariant,
                     zoneName,
                     nativeTimeString
                 )
             )
         }
         
         if let comments = meeting.comments,
            !comments.isEmpty {
             notes.append(comments)
         }
         
         for format in meeting.formats {
             let mainString = String(format: "%@ - %@", format.key, format.name)
             notes.append("\(mainString)\n\(format.description)")
         }
         
         event.notes = notes.joined(separator: "\n\n")
         
         return event
     }
     
     /* ################################################################## */
     /**
      This returns the valid activities that we can have, in our action sheet.
      */
     var validActivities: [UIActivity] {
          guard let event = attendanceEvent else { return [] }
          
          var activities: [UIActivity] = [VMF_AddToCalendar_Activity(meetingEvent: event, myController: self),
                                          VMF_OpenInRecovrr_Activity(meetingID: Int(meeting?.id ?? 0), myController: self)
          ]

          if .hybrid == meeting?.meetingType || .inPerson == meeting?.meetingType,
             let coords = meeting?.coords,
             let name = (meeting?.name ?? "SLUG-NA-MEETING".localizedVariant).urlEncodedString,
             CLLocationCoordinate2DIsValid(coords) {
               var placeMark: CLPlacemark
               if let postalAddress = meeting?.inPersonAddress {
                    placeMark = MKPlacemark(coordinate: coords, postalAddress: postalAddress)
               } else {
                    placeMark = MKPlacemark(coordinate: coords)
               }
               let apps: [VMF_OpenLocationIn_Activity.LocationHandlerApp] = [
                    .appleMaps(location: placeMark, name: name),
                    .googleMaps(location: placeMark, name: name),
                    .waze(location: placeMark, name: name)
               ]
               
               apps.forEach {
                    if nil != $0.appURL {
                         activities.append(VMF_OpenLocationIn_Activity(app: $0, myController: self))
                    }
               }
         }
          
          return activities
     }
     
     /* ################################################################## */
     /**
      Returns the Recovrr app URL when it can be opened, or in a screenshot build for the simulator or Mac Catalyst.
      */
     private var _recovrrURL: URL? {
          guard let id = self.meeting?.id,
                let url = URL(string: "rcvr://meeting/\(id)"),
                (VMF_AppDelegate.isScreenshot || UIApplication.shared.canOpenURL(url))
          else { return nil }
          
          return url
     }
}

/* ###################################################################################################################################### */
// MARK: Static Functions
/* ###################################################################################################################################### */
extension VMF_MeetingInspectorViewController {
     /* ################################################################## */
     /**
      "Cleans" a URI.
      
      - parameter urlString: The URL, as a String. It can be optional.
      
      - returns: an optional String. This is the given URI, "cleaned up" ("https://" or "tel:" may be prefixed)
      */
     private static func _cleanURI(urlString inURLString: String?) -> String? {
          guard var ret: String = inURLString?.urlEncodedString,
                let regex = try? NSRegularExpression(pattern: "^(http://|https://|tel://|tel:)", options: .caseInsensitive)
          else { return nil }
          
          // We specifically look for tel URIs.
          let wasTel = ret.lowercased().beginsWith("tel:")
          
          // Yeah, this is pathetic, but it's quick, simple, and works a charm.
          ret = regex.stringByReplacingMatches(in: ret, options: [], range: NSRange(location: 0, length: ret.count), withTemplate: "")
          
          if ret.isEmpty {
               return nil
          }
          
          if wasTel {
               ret = "tel:" + ret
          } else {
               ret = "https://" + ret
          }
          
          return ret
     }
}

/* ###################################################################################################################################### */
// MARK: Base Class Overrides
/* ###################################################################################################################################### */
extension VMF_MeetingInspectorViewController {
     /* ################################################################## */
     /**
      Called when the view hierarchy has loaded.
      */
     override func viewDidLoad() {
          /* ############################################################## */
          /**
           Accepts a phone-like ASCII string and returns its decimal digits; rejects other text.
           - parameter from: The string to be stripped.
           - returns: The stripped string.
           */
          func stripPhoneNumber(from inString: String) -> String {
               let allowedChars = CharacterSet(charactersIn: "0123456789,()-+")
               guard !inString.reduce(false, { current, next in
                    // The higher-order function stuff will convert each character into an aggregate integer, which then becomes a Unicode scalar. Very primitive, but shouldn't be a problem for us, as we only need a very limited ASCII set.
                    guard !current,
                          let cha = UnicodeScalar(next.unicodeScalars.map { $0.value }.reduce(0, +))
                    else { return true }
                    return !allowedChars.contains(cha)
               })
               else { return "" }
               
               return inString.decimalOnly
          }
          
          super.viewDidLoad()

          _setUpAttendanceButton()

          phoneButtonContainer?.accessibilityActivation = { [weak self] in self?.phoneButtonHit(()) }
          globeButtonContainer?.accessibilityActivation = { [weak self] in self?.globeButtonHit(()) }
          videoButtonContainer?.accessibilityActivation = { [weak self] in self?.videoButtonHit(()) }
          formatHeader?.accessibilityActivation = { [weak self] in self?.formatSectionHeaderHit(()) }
          inPersonHeader?.accessibilityActivation = { [weak self] in self?.locationSectionHeaderHit(()) }
          for control in [phoneButtonContainer, globeButtonContainer, videoButtonContainer] {
               control?.isAccessibilityElement = true
               control?.accessibilityTraits = .button
          }
          updateDisclosureAccessibility()
          
          meetingNameLabel?.text = meeting?.name
          phoneLabelButton?.text = phoneLabelButton?.text?.localizedVariant
          globeLabelButton?.text = globeLabelButton?.text?.localizedVariant
          videoLabelButton?.text = videoLabelButton?.text?.localizedVariant
          
          actionBarButton?.accessibilityLabel = "SLUG-ACC-ACTION-BUTTON-LABEL".localizedVariant
          actionBarButton?.accessibilityHint = "SLUG-ACC-ACTION-BUTTON-HINT".localizedVariant
          
          if nil != _recovrrURL {
               openInRecovrrButton?.isHidden = false
               openInRecovrrButton?.setTitle(openInRecovrrButton?.title(for: .normal)?.localizedVariant, for: .normal)
               openInRecovrrButton?.accessibilityLabel = openInRecovrrButton?.accessibilityLabel?.localizedVariant
               openInRecovrrButton?.accessibilityHint = openInRecovrrButton?.accessibilityHint?.localizedVariant
          } else {
               openInRecovrrButton?.isHidden = true
          }
          
          _updateNavigationBar()
          
          setTimeZone()
          setTimeAndWeekday()
          
          inProgressLabel?.text = inProgressLabel?.text?.localizedVariant
          phoneButtonContainer?.isHidden = true
          videoButtonContainer?.isHidden = true
          globeButtonContainer?.isHidden = true
          phoneInfoTextView?.isHidden = true
          commentsTextView?.isHidden = true
          linkContainer?.isHidden = true
          inPersonExtraInfoLabel?.isHidden = true
          virtualExtraInfoTextView?.isHidden = true
          
          if let formats = meeting?.formats,
             !formats.isEmpty {
               setUpFormats(formats)
          } else {
               formatHeader?.isHidden = true
               formatContainerView?.isHidden = true
          }
          
          if let comments = meeting?.comments,
             !comments.isEmpty {
               commentsTextView?.isHidden = false
               commentsTextView?.text = comments
          }
          
          var directPhoneNumberString = meeting?.directPhoneURI?.absoluteString.replacingOccurrences(of: "https://", with: "tel:") ?? ""
          
          if directPhoneNumberString.isEmpty,
             let numbersTemp = meeting?.virtualPhoneNumber {
               let numbers = stripPhoneNumber(from: numbersTemp)
               if !numbers.isEmpty {
                    directPhoneNumberString = "tel:\(numbers)"
               }
          }
          
          if !directPhoneNumberString.isEmpty {
               linkContainer?.isHidden = false
               phoneButtonContainer?.isHidden = false
          }
          
          if let directApp = meeting?.directApp {
               linkContainer?.isHidden = false
               videoButtonContainer?.isHidden = false
               videoLabelButton?.text = directApp.appName.localizedVariant
               videoButtonContainer?.accessibilityLabel = String(format: "SLUG-OPEN-IN-FORMAT".localizedVariant, directApp.appName.localizedVariant)
               videoButtonContainer?.accessibilityHint = String(format: "SLUG-ACC-VIDEO-MI-HINT-FORMAT".localizedVariant, directApp.appName.localizedVariant)
          }
          
          if let webLinkURL = meeting?.virtualURL,
             UIApplication.shared.canOpenURL(webLinkURL) {
               linkContainer?.isHidden = false
               globeButtonContainer?.isHidden = false
          }
          
          if (phoneButtonContainer?.isHidden ?? true),
             let vPhone = meeting?.virtualPhoneNumber,
             !vPhone.isEmpty {
               phoneInfoTextView?.isHidden = false
               phoneInfoTextView?.text = String(format: "SLUG-PHONE-NUMBER-FORMAT".localizedVariant, vPhone)
          }
          
          if let extraInfo = meeting?.virtualInfo,
             meeting?.comments?.lowercased() != extraInfo.lowercased(),
             !extraInfo.isEmpty {
               virtualExtraInfoTextView?.isHidden = false
               virtualExtraInfoTextView?.text = extraInfo
          }
          
          if let basicAddress = meeting?.basicInPersonAddress,
             !basicAddress.isEmpty {
               inPersonHeaderLabel?.text = inPersonHeaderLabel?.text?.localizedVariant
               inPersonHeaderLabel?.textColor = .tintColor
               inPersonAddressTextView?.text = basicAddress
               if let extraInfo = meeting?.locationInfo,
                  meeting?.comments?.lowercased() != extraInfo.lowercased(),
                  !extraInfo.isEmpty {
                    inPersonExtraInfoLabel?.isHidden = false
                    inPersonExtraInfoLabel?.text = extraInfo
               }
          }
          
          if meeting?.hasInPerson ?? false,
             let coords = meeting?.coords,
             CLLocationCoordinate2DIsValid(coords) {
               inPersonHeader?.isHidden = false
               setUpMap(coords)
          } else {
               inPersonHeader?.isHidden = true
               inPersonContainer?.isHidden = true
          }

          // A field's generic label must not replace its actual meeting content in speech.
          for label in [meetingNameLabel, timeAndDayLabel, inProgressLabel, timeZoneLabel, inPersonExtraInfoLabel] {
               label?.accessibilityValue = label?.text
          }
          for textView in [commentsTextView, phoneInfoTextView, virtualExtraInfoTextView, inPersonAddressTextView] {
               textView?.accessibilityValue = textView?.text
          }
          virtualExtraInfoTextView?.accessibilityHint = "SLUG-ACC-XTRA-INFO-MI-HINT".localizedVariant
     }
     
     /* ################################################################## */
     /**
      Called before the screen appears.
      
      - parameter inIsAnimated: True, if the appearance is animated.
      */
     override func viewWillAppear(_ inIsAnimated: Bool) {
          super.viewWillAppear(inIsAnimated)
          VMF_AppDelegate.openMeeting = self  // Let the app know that we're here.
          _openSezMe = false
          
          isFormatsOpen = false
          isLocationOpen = false
          _updateAttendanceButton()
     }
     
     /* ################################################################## */
     /**
      Called before the screen disappears.
      
      - parameter inIsAnimated: True, if the disappearance is animated.
      */
     override func viewWillDisappear(_ inIsAnimated: Bool) {
          super.viewWillDisappear(inIsAnimated)
          VMF_AppDelegate.openMeeting = nil   // Let the app know that we're done.
          presentedViewController?.dismiss(animated: false)
          if isMovingFromParent {
               hardImpactHaptic()
          }
     }
     
     /* ################################################################## */
     /**
      Called when the layout is done. We use this to set the "please animate" flag.
      */
     override func viewDidLayoutSubviews() {
          super.viewDidLayoutSubviews()
          _updateNavigationBar()
          _openSezMe = true
     }

     override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
          super.viewWillTransition(to: size, with: coordinator)
          _isTransitioningNavigationTitle = true
          coordinator.animate(alongsideTransition: nil) { [weak self] _ in
               self?._isTransitioningNavigationTitle = false
               self?._navigationTitleHiddenAtWidth = nil
               self?._updateNavigationBar()
          }
     }
}

/* ###################################################################################################################################### */
// MARK: Instance Methods
/* ###################################################################################################################################### */
extension VMF_MeetingInspectorViewController {
     /// Gives the top bar to the inspector's buttons at narrow widths and on both Duo displays.
     private func _updateNavigationBar() {
          let navigationController = navigationController as? VMF_NavigationController
          let width = navigationController?.navigationBar.bounds.width ?? view.bounds.width
          let localizedTitle = (meeting?.meetingType == .hybrid ? "SLUG-HYBRID-MEETING" : "SLUG-VIRTUAL-MEETING").localizedVariant
          let minimumTitleWidth = (localizedTitle as NSString).size(withAttributes: VMF_NavigationController.titleAttributes).width * _navigationTitleLabel.minimumScaleFactor
          // Use the space UIKit actually gives the label, including all navigation controls.
          // A changed bar width gets another layout opportunity before deciding to hide it.
          if !_isTransitioningNavigationTitle,
             navigationItem.titleView === _navigationTitleView,
             _navigationTitleLabel.text == localizedTitle,
             _navigationTitleLabel.bounds.width > 0,
             minimumTitleWidth > _navigationTitleLabel.bounds.width {
               _navigationTitleHiddenAtWidth = width
          }
          let hidesTitle = width <= Self._narrowNavigationBarWidth
               || navigationController?.usesDuoLayout == true
               || _navigationTitleHiddenAtWidth == width
          let title = hidesTitle
               ? nil
               : localizedTitle
          if navigationItem.title != title { navigationItem.title = title }
          if _navigationTitleLabel.text != title {
               _navigationTitleLabel.attributedText = title.map { NSAttributedString(string: $0, attributes: VMF_NavigationController.titleAttributes) }
          }
          let titleView = hidesTitle ? nil : _navigationTitleView
          if navigationItem.titleView !== titleView { navigationItem.titleView = titleView }

          let usesCompactLayout = navigationController?.topBarSideOcclusion != nil
          guard usesCompactLayout != _usesCompactAttendanceLayout,
                let button = iAttendBarButton?.customView as? UIButton,
                var configuration = button.configuration else { return }

          _usesCompactAttendanceLayout = usesCompactLayout
          let font = VMF_NavigationController.buttonFont
          // Leave room for Back, Share, and the checkbox beside the system controls.
          let compactTitleWidth: CGFloat = 76
          let titleWidth = (configuration.title ?? "").size(withAttributes: [.font: font]).width
          let attendanceFont = usesCompactLayout && titleWidth > compactTitleWidth
               ? font.withSize(font.pointSize * compactTitleWidth / titleWidth)
               : font
          configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
               var attributes = attributes
               attributes.font = attendanceFont
               return attributes
          }
          button.configuration = configuration
     }

     /** Keeps each disclosure's spoken state and action aligned with its visible contents. */
     func updateDisclosureAccessibility() {
          for (header, title, isOpen) in [(formatHeader, "SLUG-FORMATS-HEADER", isFormatsOpen),
                                        (inPersonHeader, "SLUG-IN-PERSON-HEADER", isLocationOpen)] {
               header?.isAccessibilityElement = true
               header?.accessibilityTraits = .button
               header?.accessibilityLabel = title.localizedVariant
               header?.accessibilityValue = (isOpen ? "SLUG-ACC-EXPANDED" : "SLUG-ACC-COLLAPSED").localizedVariant
               header?.accessibilityHint = (isOpen ? "SLUG-ACC-COLLAPSE-SECTION-HINT" : "SLUG-ACC-EXPAND-SECTION-HINT").localizedVariant
          }
     }

     /* ################################################################## */
     /**
      Sets the time and weekday (local) for the meeting.
      */
     func setTimeAndWeekday() {
         guard let meeting = meeting,
               (1..<8).contains(meeting.weekday)
         else { return }
         
         let previousStart = meeting.previousOccurrenceDateFast()
         let nextStart = meeting.nextOccurrenceDateFast()
         
         let weekdayFormatter = DateFormatter()
         weekdayFormatter.locale = .current
         weekdayFormatter.timeZone = .autoupdatingCurrent
         weekdayFormatter.setLocalizedDateFormatFromTemplate("EEEE")
         
         let timeFormatter = DateFormatter()
         timeFormatter.locale = .current
         timeFormatter.timeZone = .autoupdatingCurrent
         timeFormatter.dateStyle = .none
         timeFormatter.timeStyle = .short
         
         let weekday = weekdayFormatter.string(from: nextStart)
         let startTime = timeFormatter.string(from: nextStart)
         
         if 0 < meeting.duration {
             let endDate = nextStart.addingTimeInterval(meeting.duration)
             let endTime = timeFormatter.string(from: endDate)
             
             timeAndDayLabel?.text = String(
                 format: "SLUG-WEEKDAY-TIME-DURATION-FORMAT".localizedVariant,
                 weekday,
                 startTime,
                 endTime
             )
             
             inProgressLabel?.isHidden = !(previousStart...previousStart.addingTimeInterval(meeting.duration)).contains(.now)
         } else {
             timeAndDayLabel?.text = String(
                 format: "SLUG-WEEKDAY-TIME-FORMAT".localizedVariant,
                 weekday,
                 startTime
             )
             inProgressLabel?.isHidden = true
         }
     }
     
     /* ################################################################## */
     /**
      Sets the time zone string (or hides it).
      */
     func setTimeZone() {
          guard let meeting = meeting else { return }
          
          let timeZoneString = getMeetingTimeZone(meeting)
          if !timeZoneString.isEmpty {
               timeZoneLabel?.text = timeZoneString
          } else {
               timeZoneLabel?.isHidden = true
          }
     }
     
     /* ################################################################## */
     /**
      Initializes the map view.
      
      - parameter inCoords: The center coordinate for the map (the marker location).
      */
     func setUpMap(_ inCoords: CLLocationCoordinate2D) {
          locationMapView?.accessibilityLabel = "SLUG-IN-PERSON-HEADER".localizedVariant
          locationMapView?.accessibilityHint = "SLUG-ACC-MAP-HINT".localizedVariant
          if let initialRegion = locationMapView?.regionThatFits(MKCoordinateRegion(center: inCoords, span: MKCoordinateSpan(latitudeDelta: Self._mapRegionSizeInDegrees, longitudeDelta: Self._mapRegionSizeInDegrees))) {
               locationMapView?.region = initialRegion
               locationMapView?.addAnnotation(VMF_MapAnnotation(coordinate: inCoords, title: meeting?.name, subtitle: meeting?.basicInPersonAddress))
          }
     }
     
     /* ################################################################## */
     /**
      Populates the formats section.
      
      - parameter inFormats: An array of format instances.
      */
     func setUpFormats(_ inFormats: [SwiftBMLSDK_Parser.Meeting.Format]) {
          formatHeaderLabel?.text = formatHeaderLabel?.text?.localizedVariant
          formatHeaderLabel?.textColor = .tintColor
          formatHeader?.isHidden = false
          
          guard let formatContainerView = formatContainerView else { return }
          
          formatContainerView.isHidden = !isFormatsOpen
          
          formatContainerView.subviews.forEach { $0.removeFromSuperview() }
          
          var lastTopAnchor = formatContainerView.topAnchor
          
          for format in inFormats.enumerated() {
               let key = format.element.key
               let name = format.element.name
               let description = format.element.description
               
               let container = UIView()
               container.isAccessibilityElement = true
               container.accessibilityLabel = [key, name, description].joined(separator: ". ")
               
               let keyLabel = UILabel()
               keyLabel.font = Self._formatKeyFont
               keyLabel.adjustsFontSizeToFitWidth = true
               keyLabel.minimumScaleFactor = 0.5
               keyLabel.text = key
               container.addSubview(keyLabel)
               keyLabel.translatesAutoresizingMaskIntoConstraints = false
               keyLabel.leftAnchor.constraint(equalTo: container.leftAnchor).isActive = true
               keyLabel.topAnchor.constraint(equalTo: container.topAnchor).isActive = true
               keyLabel.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor).isActive = true
               keyLabel.widthAnchor.constraint(equalToConstant: Self._formatKeyWidth).isActive = true
               
               let nameLabel = UILabel()
               nameLabel.font = Self._formatNameFont
               nameLabel.numberOfLines = 0
               nameLabel.lineBreakMode = .byWordWrapping
               nameLabel.text = name
               container.addSubview(nameLabel)
               nameLabel.translatesAutoresizingMaskIntoConstraints = false
               nameLabel.topAnchor.constraint(equalTo: container.topAnchor).isActive = true
               nameLabel.rightAnchor.constraint(equalTo: container.rightAnchor).isActive = true
               nameLabel.leftAnchor.constraint(equalTo: keyLabel.rightAnchor, constant: Self._formatInternalSeparatorSpace).isActive = true
               
               let descriptionLabel = UILabel()
               descriptionLabel.font = Self._formatDescriptionFont
               descriptionLabel.text = description
               descriptionLabel.numberOfLines = 0
               descriptionLabel.lineBreakMode = .byWordWrapping
               container.addSubview(descriptionLabel)
               descriptionLabel.translatesAutoresizingMaskIntoConstraints = false
               descriptionLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: Self._formatInternalSeparatorSpace).isActive = true
               descriptionLabel.rightAnchor.constraint(equalTo: container.rightAnchor).isActive = true
               descriptionLabel.leftAnchor.constraint(equalTo: keyLabel.rightAnchor, constant: Self._formatInternalSeparatorSpace).isActive = true
               descriptionLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor).isActive = true
               
               formatContainerView.addSubview(container)
               container.translatesAutoresizingMaskIntoConstraints = false
               container.topAnchor.constraint(equalTo: lastTopAnchor, constant: Self._formatSeparatorSpace).isActive = true
               container.leftAnchor.constraint(equalTo: formatContainerView.leftAnchor).isActive = true
               container.rightAnchor.constraint(equalTo: formatContainerView.rightAnchor).isActive = true
               
               if format.offset == (inFormats.count - 1) {
                    container.bottomAnchor.constraint(equalTo: formatContainerView.bottomAnchor).isActive = true
               } else {
                    lastTopAnchor = container.bottomAnchor
               }
          }
     }
     
     /* ################################################################## */
     /**
      Configures the attendance button once so the label and checkbox keep their positions on tap.
      */
     private func _setUpAttendanceButton() {
          guard let iAttendBarButton else { return }

          let indicatorSize: CGFloat = 17
          var configuration = UIButton.Configuration.plain()
          configuration.title = "SLUG-I-ATTEND".localizedVariant
          configuration.baseForegroundColor = VMF_NavigationController.accentColor
          configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
               var attributes = attributes
               attributes.font = VMF_NavigationController.buttonFont
               return attributes
          }
          configuration.contentInsets = .init(top: 12, leading: 0, bottom: 12, trailing: indicatorSize + 4)
          let action = UIAction { [weak self] _ in self?._toggleAttendance() }
          let button = UIButton(configuration: configuration, primaryAction: action)

          _attendanceIndicator.tintColor = VMF_NavigationController.accentColor
          _attendanceIndicator.contentMode = .scaleAspectFit
          _attendanceIndicator.isUserInteractionEnabled = false
          _attendanceIndicator.translatesAutoresizingMaskIntoConstraints = false
          button.addSubview(_attendanceIndicator)
          NSLayoutConstraint.activate([
               _attendanceIndicator.trailingAnchor.constraint(equalTo: button.trailingAnchor),
               _attendanceIndicator.centerYAnchor.constraint(equalTo: button.centerYAnchor),
               _attendanceIndicator.widthAnchor.constraint(equalToConstant: indicatorSize),
               _attendanceIndicator.heightAnchor.constraint(equalTo: _attendanceIndicator.widthAnchor)
          ])
          iAttendBarButton.customView = button
     }

     /// Updates the checkbox and its spoken state after an attendance change.
     private func _updateAttendanceButton() {
          guard let meeting, let iAttendBarButton else { return }

          let attends = meeting.iAttend
          _attendanceIndicator.image = attends ? Self._checkedImage : Self._uncheckedImage
          let label = (attends ? "SLUG-ACC-I-ATTEND-BAR-BUTTON-LABEL" : "SLUG-ACC-I-DO-NOT-ATTEND-BAR-BUTTON-LABEL").localizedVariant
          let hint = (attends ? "SLUG-ACC-I-ATTEND-BAR-BUTTON-HINT" : "SLUG-ACC-I-DO-NOT-ATTEND-BAR-BUTTON-HINT").localizedVariant
          iAttendBarButton.customView?.accessibilityLabel = label
          iAttendBarButton.customView?.accessibilityHint = hint
          iAttendBarButton.customView?.accessibilityTraits = attends ? [.button, .selected] : .button
          iAttendBarButton.accessibilityLabel = label
          iAttendBarButton.accessibilityHint = hint
     }
     
     /* ################################################################## */
     /**
      This displays the alert for links to Zoom, telling the user they need to download the app.
      */
     func displayMacZoomAlert() {
          guard let zoomURI = URL(string: "SLUG-ZOOM-DOWNLOAD-URL".localizedVariant) else { return }
          let style: UIAlertController.Style = .alert
          let alertController = UIAlertController(title: "SLUG-ZOOM-WARING-ALERT-HEADER".localizedVariant, message: "SLUG-ZOOM-WARING-ALERT-BODY".localizedVariant, preferredStyle: style)
          
          let okAction = UIAlertAction(title: "SLUG-CANCEL-BUTTON-TEXT".localizedVariant, style: .cancel, handler: nil)
          
          alertController.addAction(okAction)
          
          let downloadAction = UIAlertAction(title: "SLUG-ZOOM-WARING-ALERT-APP-BUTTON".localizedVariant, style: .default, handler: { _ in
               VMF_AppDelegate.open(url: zoomURI)
          })
          
          alertController.addAction(downloadAction)
          
          present(alertController, animated: true, completion: nil)
     }
}

/* ###################################################################################################################################### */
// MARK: Callbacks
/* ###################################################################################################################################### */
extension VMF_MeetingInspectorViewController {
     /* ################################################################## */
     /**
      The phone in button was hit.
      
      The sender is ignored.
      */
     @IBAction func phoneButtonHit(_: Any) {
          var directPhoneNumberString = meeting?.directPhoneURI?.absoluteString.replacingOccurrences(of: "https://", with: "tel:") ?? ""
          
          if directPhoneNumberString.isEmpty,
             let numbers = meeting?.virtualPhoneNumber?.decimalOnly,
             !numbers.isEmpty {
               directPhoneNumberString = "tel:\(numbers)"
          }
          
          if !directPhoneNumberString.isEmpty,
             let directURI = URL(string: directPhoneNumberString),
             UIApplication.shared.canOpenURL(directURI) {
               hardImpactHaptic()
               VMF_AppDelegate.open(url: directURI)
          }
     }
     
     /* ################################################################## */
     /**
      The globe button was hit.
      
      The sender is ignored.
      */
     @IBAction func globeButtonHit(_: Any) {
          if let webLinkURL = meeting?.virtualURL,
             UIApplication.shared.canOpenURL(webLinkURL) {
               hardImpactHaptic()
               // Mac Catalyst offers Zoom installation guidance instead of opening Zoom web links.
               #if targetEnvironment(macCatalyst)
                    if webLinkURL.absoluteString.contains("zoom.us") {
                         displayMacZoomAlert()
                    } else {
                         VMF_AppDelegate.open(url: webLinkURL)
                    }
               #else
                    VMF_AppDelegate.open(url: webLinkURL)
               #endif
          }
     }
     
     /* ################################################################## */
     /**
      The video button was hit.
      
      The sender is ignored.
      */
     @IBAction func videoButtonHit(_: Any) {
          if let videoLinkURL = meeting?.directAppURI {
               hardImpactHaptic()
               VMF_AppDelegate.open(url: videoLinkURL)
          }
     }
     
     /* ################################################################## */
     /**
      The format header was hit (open or close the format section).
      
      The sender is ignored.
      */
     @IBAction func formatSectionHeaderHit(_: Any) {
          selectionHaptic()
          isFormatsOpen = !isFormatsOpen
     }
     
     /* ################################################################## */
     /**
      The in-person location header was hit (open or close the location section).
      
      The sender is ignored.
      */
     @IBAction func locationSectionHeaderHit(_: Any) {
          selectionHaptic()
          isLocationOpen = !isLocationOpen
     }
     
     /* ################################################################## */
     /**
      Called to handle action tasks.
      
      - parameter inButton: The action BarButtonItem
      */
     @IBAction func actionItemHit(_ inButton: UIBarButtonItem) {
          guard let meeting = meeting,
                let url = meeting.linkURL,
                let event = attendanceEvent
          else { return }
          
          let viewController = UIActivityViewController(activityItems: [url, event], applicationActivities: validActivities)
          viewController.excludedActivityTypes = [.assignToContact, .openInIBooks, .print, .saveToCameraRoll, .addToReadingList]
          
          // iPad uses a popover.
          if .pad == traitCollection.userInterfaceIdiom,
             let size = view?.bounds.size {
               viewController.modalPresentationStyle = .popover
               viewController.preferredContentSize = CGSize(width: size.width, height: size.height)
               viewController.popoverPresentationController?.barButtonItem = inButton
               viewController.popoverPresentationController?.permittedArrowDirections = [.up]
          }
          
          selectionHaptic()
          
          present(viewController, animated: true, completion: nil)
     }

     /* ################################################################## */
     /**
      The optional "Open in Recovrr" button was selected
      
      - parameter inButton: The button (ignored).
      */
     @IBAction func openInRecovrrButtonHit(_ inButton: Any) {
          guard let _recovrrURL else { return }
          UIApplication.shared.open(_recovrrURL, options: [:], completionHandler: nil)
     }

     /* ################################################################## */
     /**
      Toggles attendance for the meeting displayed in the inspector.
      */
     private func _toggleAttendance() {
          guard let meeting = meeting else { return }
          meeting.setAttendance(!meeting.iAttend)
          
          selectionHaptic()
          
          // HACK ALERT!
          // This actually prevents that momentary delay, as the table recalculates, when we go back.
          (myController as? VMF_MainViewController)?.organizedMeetings = []
          _updateAttendanceButton()
     }
}

/* ###################################################################################################################################### */
// MARK: MKMapViewDelegate Conformance
/* ###################################################################################################################################### */
extension VMF_MeetingInspectorViewController: MKMapViewDelegate {
     /* ################################################################## */
     /**
      This is called to fetch an annotation (marker) for the map.
      
      - parameter inMapView: The map view (unused).
      - parameter inAnnotation: The annotation receiving a marker view.
      - returns: The marker view for the annotation.
      */
     func mapView(_ inMapView: MKMapView, viewFor inAnnotation: MKAnnotation) -> MKAnnotationView? {
          var ret: MKAnnotationView?
          
          if let myAnnotation = inAnnotation as? VMF_MapAnnotation {
               ret = VMF_MapMarker(annotation: myAnnotation, reuseIdentifier: VMF_MapMarker.reuseID)
          }
          
          return ret
     }
}
