import AppKit
import EventKit
import IslandCore

/// Prochaine réunion (Calendrier) et rappels du jour (Rappels), lus localement avec EventKit.
/// Rien ne quitte le Mac. Relit tout quand l'agenda change, et toutes les 5 minutes ;
/// recalcule la réunion affichée et l'annonce 5 min avant toutes les 20 secondes.
@MainActor
final class AgendaProvider {
    enum Access: Equatable { case unknown, granted, denied }

    private let model: IslandModel
    private let store = EKEventStore()
    private var events: [AgendaEvent] = []
    private var announced: Set<String> = []
    private var tick: Timer?
    private var reload: Timer?
    private var lastPrefs = ""
    /// Lecture de Calendrier hors du fil principal (une requête peut prendre près d'une seconde).
    private let queue = DispatchQueue(label: "io.github.phhrt.phare.agenda", qos: .utility)
    private var fetchScheduled = false
    private var fetchGeneration = 0

    init(model: IslandModel) {
        self.model = model
        model.completeTask = { [weak self] task in self?.complete(task) }
        model.addInboxTask = { [weak self] task in self?.addToInbox(task) ?? false }
        model.reminderListNames = { [weak self] in self?.reminderListNames() ?? [] }
    }

    func start() {
        // Calendrier envoie souvent plusieurs changements d'affilée (synchronisation) : on les regroupe.
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleFetch() }
        }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.fetch() }
        }
        // Réglage activé ou désactivé -> on (re)demande l'accès et on relit.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.prefsKey != self.lastPrefs { self.requestAccessAndFetch() }
            }
        }
        NotificationCenter.default.addObserver(forName: .phareOnboardingFinished, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.model.calendarAccess = EKEventStore.authorizationStatus(for: .event) == .fullAccess ? .granted : .unknown
                self.model.remindersAccess = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess ? .granted : .unknown
                self.lastPrefs = self.prefsKey
                self.fetch()
            }
        }
        tick = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        tick?.tolerance = 2
        reload = Timer.scheduledTimer(withTimeInterval: 5 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.fetch() }
        }
        reload?.tolerance = 30
        requestAccessAndFetch()
    }

    private var prefsKey: String { "\(Prefs.agenda)|\(Prefs.reminders)|\(Prefs.remindersCount)" }

    private func requestAccessAndFetch() {
        lastPrefs = prefsKey
        Task { [weak self] in
            guard let self else { return }
            // Avant la fin de l'accueil, c'est lui qui demande : ici on lit seulement ce qui est déjà accordé.
            guard Prefs.onboardingDone else {
                self.model.calendarAccess = EKEventStore.authorizationStatus(for: .event) == .fullAccess ? .granted : .unknown
                self.model.remindersAccess = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess ? .granted : .unknown
                self.fetch()
                return
            }
            if Prefs.agenda {
                let ok = (try? await self.store.requestFullAccessToEvents()) ?? false
                self.model.calendarAccess = ok ? .granted : .denied
            }
            if Prefs.reminders {
                let ok = (try? await self.store.requestFullAccessToReminders()) ?? false
                self.model.remindersAccess = ok ? .granted : .denied
            }
            DebugLog.write("agenda: accès calendrier=\(self.model.calendarAccess) rappels=\(self.model.remindersAccess)")
            self.fetch()
        }
    }

    private func scheduleFetch() {
        guard !fetchScheduled else { return }
        fetchScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self else { return }
            self.fetchScheduled = false
            self.fetch()
        }
    }

    private func fetch() {
        fetchEvents()
        fetchReminders()
    }

    private func fetchEvents() {
        guard Prefs.agenda, EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            events = []
            update()
            return
        }
        fetchGeneration += 1
        let generation = fetchGeneration
        let store = self.store
        queue.async { [weak self] in
            let now = Date()
            let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-12 * 3600),
                                                     end: now.addingTimeInterval(Agenda.horizon + 3600), calendars: nil)
            let events = store.events(matching: predicate)
                .filter { $0.status != .canceled && !Self.declined($0) }
                .map { e in
                    AgendaEvent(id: e.calendarItemIdentifier, title: e.title ?? "Sans titre",
                                start: e.startDate, end: e.endDate, isAllDay: e.isAllDay,
                                calendar: e.calendar?.title ?? "",
                                meetingURL: MeetingLink.find(in: [e.url?.absoluteString, e.location, e.notes]))
                }
            DispatchQueue.main.async {
                guard let self, generation == self.fetchGeneration else { return }
                self.events = events
                self.update()
            }
        }
    }

    /// Invitation refusée : on ne l'annonce pas.
    nonisolated private static func declined(_ event: EKEvent) -> Bool {
        event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
    }

    private func fetchReminders() {
        guard Prefs.reminders, EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            model.agendaTasks = []
            return
        }
        let cal = Calendar.current
        let endOfDay = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date()))
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: endOfDay, calendars: nil)
        store.fetchReminders(matching: predicate) { [weak self] reminders in
            let tasks: [AgendaTask] = (reminders ?? []).map { r in
                let comps = r.dueDateComponents
                return AgendaTask(id: r.calendarItemIdentifier, title: r.title ?? "Sans titre",
                                  due: comps.flatMap { cal.date(from: $0) },
                                  hasTime: comps?.hour != nil, list: r.calendar?.title ?? "")
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.model.agendaTasks = Array(Agenda.dueToday(tasks, now: Date()).prefix(Prefs.remindersCount))
            }
        }
    }

    /// Réunion affichée et annonce 5 min avant.
    private func update() {
        let now = Date()
        let shown = Prefs.agenda ? Agenda.current(among: events, now: now) : nil
        if shown != model.agendaEvent { model.agendaEvent = shown }
        guard Prefs.agenda, Prefs.meetingToasts,
              let next = Agenda.toAnnounce(among: events, now: now, announced: announced) else { return }
        announced.insert(Agenda.announceKey(next))
        model.post(Toast(kind: .meeting(minutes: Agenda.minutesUntil(next, now: now))))
        DebugLog.write("agenda: annonce « \(next.title) »")
    }

    /// Coche un rappel, uniquement sur un clic dans l'île.
    private func complete(_ task: AgendaTask) {
        guard let reminder = store.calendarItem(withIdentifier: task.id) as? EKReminder else { return }
        reminder.isCompleted = true
        do {
            try store.save(reminder, commit: true)
            model.agendaTasks.removeAll { $0.id == task.id }
            DebugLog.write("agenda: rappel coché")
        } catch {
            DebugLog.write("agenda: échec en cochant un rappel : \(error.localizedDescription)")
        }
        fetchReminders()
    }

    /// Liste qui reçoit l'ajout rapide : celle choisie dans les réglages, sinon une liste dont le nom contient
    /// « Inbox », sinon la liste par défaut de Rappels.
    private func inboxList() -> EKCalendar? {
        let lists = store.calendars(for: .reminder)
        if !Prefs.inboxList.isEmpty, let chosen = lists.first(where: { $0.title == Prefs.inboxList }) { return chosen }
        return lists.first { $0.title.localizedCaseInsensitiveContains("inbox") } ?? store.defaultCalendarForNewReminders()
    }

    /// Crée la tâche tapée dans l'île. Une heure précise ajoute une alerte, comme dans Rappels.
    private func addToInbox(_ task: QuickTask) -> Bool {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess, let list = inboxList() else {
            DebugLog.write("agenda: ajout rapide impossible (accès Rappels ou liste)")
            return false
        }
        let reminder = EKReminder(eventStore: store)
        reminder.title = task.title
        reminder.calendar = list
        if let due = task.due {
            let units: Set<Calendar.Component> = task.hasTime ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day]
            reminder.dueDateComponents = Calendar.current.dateComponents(units, from: due)
            if task.hasTime { reminder.addAlarm(EKAlarm(absoluteDate: due)) }
        }
        do {
            try store.save(reminder, commit: true)
            DebugLog.write("agenda: tâche ajoutée dans « \(list.title) »\(task.due == nil ? "" : " avec échéance")")
            fetchReminders()
            return true
        } catch {
            DebugLog.write("agenda: échec de l'ajout rapide : \(error.localizedDescription)")
            return false
        }
    }

    /// Noms des listes de Rappels, pour les réglages.
    func reminderListNames() -> [String] {
        store.calendars(for: .reminder).map(\.title).sorted()
    }

    /// Ouvre la page de confidentialité correspondante dans Réglages Système.
    static func openPrivacySettings(reminders: Bool) {
        let pane = reminders ? "Privacy_Reminders" : "Privacy_Calendars"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
