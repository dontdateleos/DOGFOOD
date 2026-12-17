import Foundation

/* The warm-up's and cool-down's rows as the app writes them before they are tidied for the
   screen (each item's html), in the same order as warmupKeyed and cooldownKeyed. The exercise
   figure a row shows is picked from these words (PM.idFor(it.html)), not the tidied ones; a row
   of prose gets no figure (nil). */
extension Warmup {
    public static func warmupLines(_ d: Day, content C: Content) -> [String?] {
        capDrillList(warmupItems(d, content: C)).map { $0.prose ? nil : $0.html }
    }
    public static func cooldownLines(_ d: Day, content C: Content) -> [String?] {
        cooldownItems(d, content: C).map { $0.prose ? nil : $0.html }
    }
}
