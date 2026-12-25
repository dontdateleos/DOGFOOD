import SwiftUI
import AppCore
import StoreCore

/* SECTIONS in the app (AppCore Sections holds the rules): which tabs there are, and what a flip of
   Fuel or Recover in Settings › Sections does beyond the stored word. */
extension AppModel {
    /// The tabs that are on, in the bar's order. The tab bar, the swipe and the warm-up walk these.
    var tabs: [Tab] { Sections.tabs(records).compactMap { Tab(rawValue: $0) } }

    /// The open tab was switched off (here, by a restore or from the account): Train opens, with no sweep.
    func leaveClosedTab() {
        if !tabs.contains(tab) { tab = .train }
    }

    func setFuelSection(_ on: Bool) {
        write(Sections.setFuel(on))
        leaveClosedTab()
        showToast(Sections.toast(fuel: on))
    }

    /// Off also takes back what is already waiting to go out: the Low Charge note and both bedtime
    /// reminders, and stops Apple Health being read for sleep and the night's figures; on reads them
    /// again, 60 days back. (The refresh after the write schedules none while it is off.)
    func setRecoverSection(_ on: Bool) {
        write(Sections.setRecover(on))
        leaveClosedTab()
        if !on {
            for id in [LowChargeMorning.id, "bedtime", "bedtimeTonight"] { Reminders.shared.cancel(id) }
            Reminders.clearTonight()
            moment = moment?.kind == .sleep ? nil : moment
        }
        HealthWriter.shared.watchAgain(self)
        if on { Task { await HealthReader.shared.recoverBack(self) } }
        showToast(Sections.toast(recover: on))
        NativeBridge.refresh(self, now: true)
    }

    /// -PMScreen names for the pictures: the Sections page, and the app with sections off (made-up settings).
    func openSectionsShot(_ s: String) -> Bool {
        switch s {
        case "sections": tab = .build; settingsOpen = true; settingsPath = ["sections"]
        case "sectionsoff": write(Sections.setFuel(false) + Sections.setRecover(false), quiet: true); tab = .train
        case "trainnorecover": write(Sections.setRecover(false), quiet: true); tab = .train
        case "tracknorecover": write(Sections.setRecover(false), quiet: true); tab = .track
        case "settingsnorecover": write(Sections.setRecover(false), quiet: true); tab = .train; settingsOpen = true
        case "notifnorecover": write(Sections.setRecover(false), quiet: true); tab = .train; settingsOpen = true; settingsPath = ["notifications"]
        default: return false
        }
        return true
    }
}
