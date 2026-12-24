import SwiftUI
import Security
import Coeur
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: Réseau
/// Envoie les demandes. Aucun cache, aucun cookie, aucune redirection suivie : une clé ne part qu'à l'adresse du profil.
final class Reseau: NSObject, TransportHTTP, URLSessionTaskDelegate, @unchecked Sendable {
    static let partage = Reseau()
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpShouldSetCookies = false; c.urlCache = nil; c.requestCachePolicy = .reloadIgnoringLocalCacheData; c.waitsForConnectivity = false
        return URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }()
    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest) async -> URLRequest? { nil }

    func envoyer(_ r: RequeteHTTP) async throws -> ReponseHTTP {
        var q = URLRequest(url: r.url, timeoutInterval: r.delai)
        q.httpMethod = r.methode; q.httpBody = r.corps
        for (k, v) in r.entetes { q.setValue(v, forHTTPHeaderField: k) }
        do {
            let (d, h) = try await session.data(for: q)
            guard let h = h as? HTTPURLResponse else { throw ErreurIA.illisible }
            return ReponseHTTP(code: h.statusCode, donnees: d, attente: h.value(forHTTPHeaderField: "retry-after").flatMap(Double.init))
        } catch let e as URLError {
            let local = AdresseIA.surCeMac(r.url.host ?? "")
            switch e.code {
            case .cancelled: throw CancellationError()
            case .timedOut: throw ErreurIA.delai
            case .cannotConnectToHost where local: throw ErreurIA.reseau(L("ia.moteur_local_repond_0_1", "Le moteur local ne répond pas sur {0}:{1}. Est-il installé et démarré ?", r.url.host ?? "", r.url.port ?? 80))
            case .notConnectedToInternet, .networkConnectionLost: throw ErreurIA.reseau(L("ia.connexion_internet_analyse_par_regles", "Pas de connexion internet. L'analyse par règles locales reste disponible."))
            case .cannotFindHost, .dnsLookupFailed: throw ErreurIA.reseau(L("ia.serveur_0_introuvable_verifiez_adresse", "Le serveur « {0} » est introuvable. Vérifiez l'adresse.", r.url.host ?? ""))
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot: throw ErreurIA.reseau(L("ia.connexion_securisee_0_echoue", "La connexion sécurisée avec « {0} » a échoué.", r.url.host ?? ""))
            default: throw ErreurIA.reseau(L("ia.service_pu_etre_joint_0", "Le service n'a pas pu être joint : {0}", e.localizedDescription))
            }
        }
    }
}

// MARK: Trousseau
/// Clés d'API, une par profil, dans le trousseau de macOS et nulle part ailleurs.
enum Trousseau {
    /// Un essai avec `--donnees` ne touche pas aux vraies clés.
    private static let service = Lanceur.argument("--donnees") == nil && Lanceur.argument("--captures") == nil ? "LearningTrackAI" : "LearningTrackAI-essai"
    static let ancienCompte = "cle-claude"
    static func compte(_ profil: UUID) -> String { "profil-" + profil.uuidString }
    private static func base(_ compte: String) -> [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: compte] }

    static func lire(_ compte: String) -> String? {
        var r: CFTypeRef?
        guard SecItemCopyMatching(base(compte).merging([kSecReturnData as String: true]) { $1 } as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    /// Ne lit pas la clé : macOS n'a donc rien à demander.
    static func existe(_ compte: String) -> Bool { SecItemCopyMatching(base(compte) as CFDictionary, nil) == errSecSuccess }
    static func ecrire(_ s: String, _ compte: String) throws {
        let d = Data(s.utf8)
        var r = SecItemUpdate(base(compte) as CFDictionary, [kSecValueData as String: d] as CFDictionary)
        if r == errSecItemNotFound { r = SecItemAdd(base(compte).merging([kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked]) { $1 } as CFDictionary, nil) }
        guard r == errSecSuccess else { throw ErreurImport(L("ia.trousseau_refuse_cle_code_0", "Le trousseau a refusé la clé (code {0}).", r)) }
    }
    static func supprimer(_ compte: String) { SecItemDelete(base(compte) as CFDictionary) }
}

// MARK: IA d'Apple
struct MoteurApple: MoteurIA {
    var nom: String { L("ia.ia_apple_mac", "IA d'Apple, sur ce Mac") }
    var capacite: Int { 7000 }
    /// nil si le modèle d'Apple est utilisable ; sinon, la raison donnée par macOS.
    static var empechement: String? {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return nil
            case .unavailable(.deviceNotEligible): return L("ia.mac_compatible_apple_intelligence", "Ce Mac n'est pas compatible avec Apple Intelligence.")
            case .unavailable(.appleIntelligenceNotEnabled): return L("ia.apple_intelligence_desactivee_activez_reglages", "Apple Intelligence est désactivée. Activez-la dans Réglages Système > Apple Intelligence et Siri.")
            case .unavailable(.modelNotReady): return L("ia.modele_apple_pret_macos_telecharge", "Le modèle d'Apple n'est pas prêt : macOS le télécharge peut-être encore. Réessayez plus tard.")
            case .unavailable: return L("ia.macos_indique_modele_apple_indisponible", "macOS indique que le modèle d'Apple est indisponible, sans en préciser la raison.")
            }
        }
        #endif
        return L("ia.ia_apple_demande_macos_26", "L'IA d'Apple demande macOS 26 ou plus récent.")
    }
    func repondre(_ d: DemandeIA) async throws -> ReponseIA {
        if let e = Self.empechement { throw ErreurIA.indisponible(e) }
        guard d.caracteres <= capacite + 4000 else { throw ErreurIA.tropLong(d.caracteres, capacite) }
        #if canImport(FoundationModels)
        if #available(macOS 26, *) {
            let avant = d.messages.dropLast().map { ($0.role == .utilisateur ? "Question : " : "Réponse : ") + $0.texte }.joined(separator: "\n")
            do {
                let r = try await LanguageModelSession(instructions: d.systeme).respond(to: (avant.isEmpty ? "" : "Échanges précédents :\n\(avant)\n\n") + (d.messages.last?.texte ?? ""))
                return ReponseIA(texte: r.content)
            } catch is CancellationError { throw CancellationError() } catch { throw ErreurIA.indisponible(L("ia.ia_apple_pu_repondre_0", "L'IA d'Apple n'a pas pu répondre : {0}", error.localizedDescription)) }
        }
        #endif
        throw ErreurIA.indisponible(L("ia.ia_apple_disponible", "L'IA d'Apple n'est pas disponible."))
    }
}

/// Ce que ce Mac sait réellement faire, vérifié au moment de l'affichage.
struct DiagnosticMac {
    var systeme = "", puce = "", memoire = ""
    var apple: String?
    /// Serveurs locaux qui répondent, avec leur nombre de modèles.
    var serveurs: [(nom: String, detail: String, actif: Bool)] = []

    static func lire() async -> DiagnosticMac {
        var d = DiagnosticMac()
        let v = ProcessInfo.processInfo.operatingSystemVersion
        d.systeme = "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        var n = 0; sysctlbyname("machdep.cpu.brand_string", nil, &n, nil, 0)
        var t = [CChar](repeating: 0, count: max(1, n)); sysctlbyname("machdep.cpu.brand_string", &t, &n, nil, 0)
        d.puce = String(cString: t); d.memoire = L("ia.0_go_memoire", "{0} Go de mémoire", ProcessInfo.processInfo.physicalMemory / 1_073_741_824)
        d.apple = MoteurApple.empechement
        for id in ["ollama", "lmstudio"] {
            let f = FournisseurIA.trouver(id)
            var p = ProfilIA(fournisseur: f); p.delai = 5
            do {
                let l = try await ClientIA(profil: p, cle: nil, transport: Reseau.partage).modeles().filter { $0.compatible != false }
                d.serveurs.append((f.nom, l.isEmpty ? L("ia.demarre_mais_aucun_modele_installe", "Démarré, mais aucun modèle installé") : L("ia.demarre_0_modele", "Démarré, {0} modèle(s)", l.count), !l.isEmpty))
            } catch { d.serveurs.append((f.nom, L("ia.non_detecte_mac", "Non détecté sur ce Mac"), false)) }
        }
        return d
    }
}

// MARK: Profils
/// Profils enregistrés, moteur par défaut, limites et accords d'envoi.
@MainActor
final class ServiceIA: ObservableObject, RegistreUsage {
    @Published private(set) var profils: [ProfilIA] = []
    @Published private(set) var defaut: BrouillonImport.Moteur = .regles
    @Published private(set) var clesPresentes: Set<UUID> = []
    weak var app: AppModel?
    /// Accords déjà donnés pendant cette session : profil, adresse et documents exacts.
    private var accords: Set<String> = []

    func charger() {
        guard let app else { return }
        profils = app.lire { $0.lireEtat("profilsIA", [ProfilIA].self) } ?? []
        defaut = app.lire { $0.lireEtat("moteurIA", BrouillonImport.Moteur.self) } ?? .regles
        // La clé Claude de la 1.1 devient un profil.
        if profils.isEmpty, Trousseau.existe(Trousseau.ancienCompte), let k = Trousseau.lire(Trousseau.ancienCompte) {
            var p = ProfilIA(fournisseur: .trouver("anthropic")); p.modele = UserDefaults.standard.string(forKey: "modeleClaude") ?? ""
            if (try? enregistrer(p, cle: k)) != nil { Trousseau.supprimer(Trousseau.ancienCompte) }
        }
        clesPresentes = Set(profils.filter { Trousseau.existe(Trousseau.compte($0.id)) }.map(\.id))
        if case .profil(let i) = defaut, !profils.contains(where: { $0.id == i }) { defaut = .regles }
    }
    /// `cle` nil : la clé enregistrée ne change pas.
    func enregistrer(_ p: ProfilIA, cle: String?) throws {
        var p = p; p.adresse = try AdresseIA.controler(p.adresse); p.modele = p.modele.trimmingCharacters(in: .whitespaces)
        if p.nom.trimmingCharacters(in: .whitespaces).isEmpty { p.nom = p.description.nom }
        if let cle, !cle.isEmpty { try Trousseau.ecrire(cle, Trousseau.compte(p.id)); clesPresentes.insert(p.id) }
        if let i = profils.firstIndex(where: { $0.id == p.id }) { profils[i] = p } else { profils.append(p) }
        try sauver()
    }
    func supprimer(_ id: UUID) {
        Trousseau.supprimer(Trousseau.compte(id)); clesPresentes.remove(id); profils.removeAll { $0.id == id }
        if defaut == .profil(id) { defaut = .regles }
        do { try sauver() } catch { app?.erreur = error.localizedDescription }
    }
    func choisirDefaut(_ m: BrouillonImport.Moteur) { defaut = m; do { try sauver() } catch { app?.erreur = error.localizedDescription } }
    private func sauver() throws { try app?.lancer { try $0.ecrireEtat("profilsIA", profils); try $0.ecrireEtat("moteurIA", defaut) } }

    func profil(_ m: BrouillonImport.Moteur) -> ProfilIA? { if case .profil(let i) = m { return profils.first { $0.id == i } }; return nil }
    func nom(_ m: BrouillonImport.Moteur) -> String {
        switch m { case .regles: return L("ia.regles_locales_sans_ia", "Règles locales, sans IA"); case .apple: return L("ia.ia_apple_mac_2", "IA d'Apple (sur ce Mac)"); case .profil: return profil(m).map { "\($0.nom) : \($0.modele)" } ?? L("ia.profil_supprime", "Profil supprimé") }
    }
    /// Moteurs proposés à l'utilisateur. Les règles locales sont toujours là : l'application marche sans IA.
    var choix: [BrouillonImport.Moteur] { [.regles] + (MoteurApple.empechement == nil ? [.apple] : []) + profils.filter { !$0.modele.isEmpty }.map { .profil($0.id) } }
    func client(_ p: ProfilIA, cle: String? = nil) -> ClientIA { ClientIA(profil: p, cle: cle ?? Trousseau.lire(Trousseau.compte(p.id)), transport: Reseau.partage, registre: self) }
    /// nil : règles locales.
    func moteur(_ m: BrouillonImport.Moteur) throws -> (any MoteurIA)? {
        switch m {
        case .regles: return nil
        case .apple: if let e = MoteurApple.empechement { throw ErreurIA.indisponible(e) }; return MoteurApple()
        case .profil: guard let p = profil(m) else { throw ErreurIA.indisponible(L("ia.profil_ia_existe_plus_choisissez", "Ce profil d'IA n'existe plus. Choisissez-en un autre.")) }; return client(p)
        }
    }

    // MARK: Limites
    func autoriser(_ p: ProfilIA, entree: Int) async throws {
        let l = app?.lire { try $0.usages(depuis: Calendar.francais.mois(Date())) } ?? []
        try LimitesIA.controler(p, l, entree: entree)
    }
    func noter(_ u: UsageIA) async { do { try app?.lancer { try $0.noter(u) } } catch { app?.erreur = error.localizedDescription } }
    func usage(_ p: ProfilIA) -> String {
        let l = (app?.lire { try $0.usages(depuis: Calendar.francais.mois(Date())) } ?? []).filter { $0.profil == p.id }
        guard !l.isEmpty else { return L("ia.aucune_demande_mois_ci", "Aucune demande ce mois-ci") }
        let c = l.compactMap(\.cout)
        return L("ia.0_demande_mois_ci_1", "{0} demande(s) ce mois-ci, {1} jetons", l.count, (l.reduce(0) { $0 + $1.entree + $1.sortie }).formatted()) + (c.isEmpty ? L("ia.cout_inconnu", ", coût inconnu") : L("ia.cout_estime_0", ", coût estimé {0}", c.reduce(0, +).formatted(.number.precision(.fractionLength(2...4)))))
    }

    // MARK: Accord avant envoi
    /// Demande l'accord si le texte quitte le Mac. Le même envoi, au même endroit, n'est demandé qu'une fois par session.
    func accord(_ m: BrouillonImport.Moteur, contenu: String, caracteres: Int, demandes: Int, extrait: String, cle: String?) -> Bool {
        guard let p = profil(m), p.envoieDehors else { return true }
        let k = cle.map { "\(p.id)|\(p.adresse)|\(p.modele)|\($0)" }
        if let k, accords.contains(k) { return true }
        let jetons = DemandeIA.jetons(caracteres)
        let cout = p.cout(entree: jetons, sortie: 0).map { L("ia.cout_estime_envoi_0_reponse", "Coût estimé de l'envoi : {0} (la réponse s'y ajoute).", $0.formatted(.number.precision(.fractionLength(2...4)))) } ?? L("ia.cout_inconnu_prix_modele_renseignes", "Coût inconnu : les prix du modèle ne sont pas renseignés.")
        let a = NSAlert(); a.alertStyle = .warning
        a.messageText = L("ia.envoyer_documents_0", "Envoyer ces documents à {0} ?", p.description.nom)
        a.informativeText = L("ia.destinataire_0_modele_1_votre", "Destinataire : {0}, modèle {1}, avec votre compte.\nEnvoyé : {2}\nVolume : environ {3} caractères, {4} demande(s). {5}\nVos sessions, dates et notes ne sont pas envoyées.\n\nDébut du texte :\n{6}", p.modeleDistant ? L("ia.modele_execute_internet_par_ollama", "un modèle exécuté sur internet par Ollama") : p.hote, p.modele, contenu, caracteres.formatted(), demandes, cout, extrait.prefix(300))
        a.addButton(withTitle: L("commun.annuler", "Annuler")); a.addButton(withTitle: L("commun.envoyer", "Envoyer"))
        guard a.runModal() == .alertSecondButtonReturn else { return false }
        if let k { accords.insert(k) }
        return true
    }
}

/// Choix du moteur, identique partout.
struct ChoixMoteur: View {
    @EnvironmentObject private var ia: ServiceIA
    var titre = L("ia.moteur", "Moteur")
    var sansRegles = false
    @Binding var moteur: BrouillonImport.Moteur
    var body: some View {
        let l = ia.choix.filter { !sansRegles || $0 != .regles }
        Picker(titre, selection: $moteur) {
            ForEach(l, id: \.self) { m in Text(ia.nom(m) + (ia.profil(m)?.envoieDehors == true ? L("ia.ligne", " (en ligne)") : "")).tag(m) }
            if !l.contains(moteur) { Text(sansRegles ? L("ia.aucune_ia_choisie", "Aucune IA choisie") : ia.nom(moteur)).tag(moteur) }
        }
    }
}
