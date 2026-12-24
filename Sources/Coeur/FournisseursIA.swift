import Foundation

// MARK: Description des fournisseurs et des profils

/// Un fournisseur décrit une adresse et une façon de parler. Pour en ajouter un : une ligne ici,
/// et un nouvel `AdaptateurIA` seulement si son protocole est inédit.
public struct FournisseurIA: Identifiable, Hashable, Sendable {
    public enum Protocole: String, Sendable { case openai, anthropic, gemini, ollama }
    public var id: String, nom: String, protocole: Protocole, adresse: String
    public var cleRequise = true
    /// Moteur installé sur ce Mac.
    public var local = false
    public var aide = ""

    public static let tous: [FournisseurIA] = [
        .init(id: "openai", nom: "OpenAI", protocole: .openai, adresse: "https://api.openai.com/v1"),
        .init(id: "anthropic", nom: "Anthropic Claude", protocole: .anthropic, adresse: "https://api.anthropic.com/v1"),
        .init(id: "gemini", nom: "Google Gemini", protocole: .gemini, adresse: "https://generativelanguage.googleapis.com/v1beta"),
        .init(id: "mistral", nom: "Mistral AI", protocole: .openai, adresse: "https://api.mistral.ai/v1"),
        .init(id: "deepseek", nom: "DeepSeek", protocole: .openai, adresse: "https://api.deepseek.com"),
        .init(id: "openrouter", nom: "OpenRouter", protocole: .openai, adresse: "https://openrouter.ai/api/v1"),
        .init(id: "personnalise", nom: L("ia.autre_compatible_openai", "Autre (compatible OpenAI)"), protocole: .openai, adresse: "", cleRequise: false, aide: L("ia.saisissez_adresse_api_jusqu_v1", "Saisissez l'adresse de l'API, jusqu'à /v1 compris.")),
        .init(id: "ollama", nom: "Ollama", protocole: .ollama, adresse: "http://localhost:11434", cleRequise: false, local: true, aide: L("ia.logiciel_libre_distinct_apple_installer", "Logiciel libre, distinct d'Apple, à installer séparément (ollama.com).")),
        .init(id: "lmstudio", nom: "LM Studio", protocole: .openai, adresse: "http://localhost:1234/v1", cleRequise: false, local: true, aide: L("ia.logiciel_distinct_apple_demarrez_son", "Logiciel distinct d'Apple. Démarrez son serveur local avant de tester.")),
        .init(id: "serveurlocal", nom: L("ia.autre_serveur_local_compatible_openai", "Autre serveur local (compatible OpenAI)"), protocole: .openai, adresse: "http://localhost:8080/v1", cleRequise: false, local: true, aide: L("ia.par_exemple_llama_cpp_mlx", "Par exemple llama.cpp ou MLX.")),
    ]
    public static func trouver(_ id: String) -> FournisseurIA { tous.first { $0.id == id } ?? tous.first { $0.id == "personnalise" }! }
    /// Exemple de réglage avancé accepté par ce protocole. L'API de Claude refuse `temperature` depuis sa version 2026-10-21.
    public var exempleParametres: String {
        switch protocole { case .openai: return #"{"temperature": 0.2}"#; case .anthropic: return #"{"output_config": {"effort": "low"}}"#; case .gemini: return #"{"generationConfig": {"temperature": 0.2}}"#; case .ollama: return #"{"options": {"temperature": 0.2}}"# }
    }
    public var adaptateur: any AdaptateurIA {
        switch protocole { case .openai: return AdaptateurOpenAI(officiel: id == "openai"); case .anthropic: return AdaptateurAnthropic(); case .gemini: return AdaptateurGemini(); case .ollama: return AdaptateurOllama() }
    }
}

/// Connexion enregistrée. La clé n'y figure jamais : elle est dans le trousseau, sous l'identifiant du profil.
public struct ProfilIA: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var nom = ""
    public var fournisseur: String
    public var modele = ""
    public var adresse: String
    /// Dernier test réussi avec ce modèle, cette adresse et cette clé.
    public var verifieLe: Date?
    /// Taille de contexte annoncée par le fournisseur, en jetons.
    public var contexte: Int?
    /// Modèle listé par un moteur local mais exécuté ailleurs.
    public var modeleDistant = false
    public var delai: Double = 180
    public var sortieMax = 8000
    public var appelsParJour = 100
    /// Zéro : pas de limite.
    public var jetonsParMois = 0
    public var budgetParMois: Double = 0
    /// Prix par million de jetons, dans la monnaie du fournisseur. Nil : coût inconnu.
    public var prixEntree: Double?, prixSortie: Double?
    /// Réglages propres au fournisseur, en JSON, ajoutés à chaque demande.
    public var parametres = ""
    public init(fournisseur: FournisseurIA) { self.fournisseur = fournisseur.id; adresse = fournisseur.adresse; nom = fournisseur.nom; if fournisseur.local { sortieMax = 4096; delai = 600 } }

    public var description: FournisseurIA { FournisseurIA.trouver(fournisseur) }
    public var hote: String { URLComponents(string: adresse)?.host ?? adresse }
    /// Vrai si un document envoyé à ce profil quitte le Mac.
    public var envoieDehors: Bool { !AdresseIA.surCeMac(hote) || modeleDistant || modele.hasSuffix("cloud") }
    public func cout(entree: Int, sortie: Int) -> Double? {
        guard let a = prixEntree, let b = prixSortie else { return nil }
        return (Double(entree) * a + Double(sortie) * b) / 1_000_000
    }
}

public struct ModeleIA: Hashable, Identifiable, Sendable {
    public var id: String, nom: String
    public var contexte: Int?, sortieMax: Int?
    /// nil : le fournisseur ne dit pas si ce modèle répond à des messages.
    public var compatible: Bool?
    public var distant = false
    public var prixEntree: Double?, prixSortie: Double?
    public init(id: String, nom: String? = nil, contexte: Int? = nil, sortieMax: Int? = nil, compatible: Bool? = nil) { self.id = id; self.nom = nom ?? id; self.contexte = contexte; self.sortieMax = sortieMax; self.compatible = compatible }
}

// MARK: Demandes et réponses

public struct DemandeIA: Sendable {
    public struct Message: Codable, Hashable, Sendable {
        public enum Role: String, Codable, Sendable { case utilisateur, assistant }
        public var role: Role, texte: String
        public init(_ role: Role, _ texte: String) { self.role = role; self.texte = texte }
    }
    public var action: String, systeme: String, messages: [Message], json: Bool
    public init(action: String, systeme: String, messages: [Message], json: Bool = false) { self.action = action; self.systeme = systeme; self.messages = messages; self.json = json }
    public var caracteres: Int { systeme.count + messages.reduce(0) { $0 + $1.texte.count } }
    /// Ordre de grandeur, pour annoncer un coût et vérifier les limites avant l'envoi.
    public var jetonsEstimes: Int { Self.jetons(caracteres) }
    public static func jetons(_ caracteres: Int) -> Int { caracteres / 3 + 1 }
}
public struct ReponseIA: Sendable {
    public var texte: String, entree: Int?, sortie: Int?, coupee: Bool
    public init(texte: String, entree: Int? = nil, sortie: Int? = nil, coupee: Bool = false) { self.texte = texte; self.entree = entree; self.sortie = sortie; self.coupee = coupee }
}

public enum ErreurIA: LocalizedError, Equatable, Sendable {
    case cleManquante, cleRefusee(String), accesRefuse(String), creditEpuise(String), modeleIntrouvable(String), tropDeDemandes(String), serveur(Int, String), demandeRefusee(String), adresse(String), reseau(String), delai, illisible, refus(String), coupee, limite(String), tropLong(Int, Int), indisponible(String)
    public var errorDescription: String? {
        func avec(_ s: String, _ d: String) -> String { d.isEmpty ? s : s + L("ia.reponse_service_0", " Réponse du service : « {0} »", d) }
        switch self {
        case .cleManquante: return L("ia.aucune_cle_api_enregistree_profil", "Aucune clé d'API n'est enregistrée pour ce profil.")
        case .cleRefusee(let d): return avec(L("ia.fournisseur_refuse_cle_api_verifiez", "Le fournisseur refuse la clé d'API. Vérifiez qu'elle est complète et active."), d)
        case .accesRefuse(let d): return avec(L("ia.cle_droit_utiliser_service_modele", "Cette clé n'a pas le droit d'utiliser ce service ou ce modèle."), d)
        case .creditEpuise(let d): return avec(L("ia.credit_compte_chez_fournisseur_insuffisant", "Le crédit du compte chez ce fournisseur est insuffisant."), d)
        case .modeleIntrouvable(let d): return avec(L("ia.modele_adresse_introuvable_actualisez_liste", "Modèle ou adresse introuvable. Actualisez la liste des modèles."), d)
        case .tropDeDemandes(let d): return avec(L("ia.fournisseur_limite_nombre_demandes_quota", "Le fournisseur limite le nombre de demandes ou le quota est atteint. Réessayez plus tard."), d)
        case .serveur(let c, let d): return avec(L("ia.service_difficulte_erreur_0_reessayez", "Le service est en difficulté (erreur {0}). Réessayez dans quelques minutes.", c), d)
        case .demandeRefusee(let d): return avec(L("ia.service_accepte_demande", "Le service n'accepte pas cette demande."), d)
        case .adresse(let d): return d
        case .reseau(let d): return d
        case .delai: return L("ia.service_repondu_temps_reessayez_augmentez", "Le service n'a pas répondu à temps. Réessayez, ou augmentez le délai dans le profil.")
        case .illisible: return L("ia.reponse_service_pu_etre_lue", "La réponse du service n'a pas pu être lue. L'adresse est-elle la bonne ?")
        case .refus(let d): return avec(L("ia.modele_refuse_repondre", "Le modèle a refusé de répondre."), d)
        case .coupee: return L("ia.reponse_ete_coupee_avant_fin", "La réponse a été coupée avant la fin. Augmentez la longueur maximale de réponse dans le profil.")
        case .limite(let d): return d
        case .tropLong(let n, let m): return L("ia.texte_trop_long_moteur_0", "Texte trop long pour ce moteur ({0} caractères, {1} au plus).", n, m)
        case .indisponible(let d): return d
        }
    }
}

/// Tout ce qui sait répondre à une demande : fournisseur en ligne, moteur local, IA d'Apple.
public protocol MoteurIA: Sendable {
    var nom: String { get }
    /// Nombre de caractères acceptés en une demande.
    var capacite: Int { get }
    func repondre(_ d: DemandeIA) async throws -> ReponseIA
}

// MARK: Transport
public struct RequeteHTTP: Sendable {
    public var url: URL, methode = "GET", entetes: [String: String] = [:], corps: Data? = nil, delai: Double = 60
}
public struct ReponseHTTP: Sendable {
    public var code: Int, donnees: Data, attente: Double?
    public init(code: Int, donnees: Data, attente: Double? = nil) { self.code = code; self.donnees = donnees; self.attente = attente }
}
public protocol TransportHTTP: Sendable { func envoyer(_ r: RequeteHTTP) async throws -> ReponseHTTP }

public enum AdresseIA {
    public static func surCeMac(_ hote: String) -> Bool { let h = hote.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]")); return h == "localhost" || h == "::1" || h.range(of: #"^127(\.\d{1,3}){3}$"#, options: .regularExpression) != nil }
    /// Une clé ou un document ne part jamais en clair vers une autre machine.
    public static func controler(_ s: String) throws -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: #"/+$"#, with: "", options: .regularExpression)
        guard !t.isEmpty else { throw ErreurIA.adresse(L("ia.indiquez_adresse_serveur", "Indiquez l'adresse du serveur.")) }
        guard let u = URLComponents(string: t), let h = u.host, !h.isEmpty, let p = u.scheme?.lowercased(), ["http", "https"].contains(p) else { throw ErreurIA.adresse(L("ia.adresse_serveur_valable_exemple_https", "L'adresse du serveur n'est pas valable. Exemple : https://api.exemple.com/v1")) }
        guard u.user == nil, u.password == nil else { throw ErreurIA.adresse(L("ia.mettez_identifiant_adresse_utilisez_champ", "Ne mettez pas d'identifiant dans l'adresse : utilisez le champ Clé d'API.")) }
        guard u.query == nil, u.fragment == nil else { throw ErreurIA.adresse(L("ia.adresse_serveur_doit_contenir_ni", "L'adresse du serveur ne doit pas contenir « ? » ni « # ».")) }
        guard p == "https" || surCeMac(h) else { throw ErreurIA.adresse(L("ia.adresse_chiffree_utilisez_https_http", "Cette adresse n'est pas chiffrée. Utilisez https:// ; http:// n'est accepté que pour un moteur installé sur ce Mac.")) }
        return t
    }
}

// MARK: Adaptateurs
public protocol AdaptateurIA: Sendable {
    func requeteModeles(_ base: String, cle: String?, suite: String?) throws -> RequeteHTTP
    func lireModeles(_ d: Data) throws -> (modeles: [ModeleIA], suite: String?)
    func requete(_ d: DemandeIA, profil: ProfilIA, base: String, cle: String?) throws -> RequeteHTTP
    func lire(_ d: Data) throws -> ReponseIA
}
extension AdaptateurIA {
    func url(_ s: String) throws -> URL { guard let u = URL(string: s) else { throw ErreurIA.adresse(L("ia.adresse_serveur_valable", "L'adresse du serveur n'est pas valable.")) }; return u }
    func objet(_ d: Data) throws -> [String: Any] { guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { throw ErreurIA.illisible }; return o }
    /// Ajoute les réglages propres au profil, sans laisser remplacer ce que l'application contrôle.
    func corps(_ c: [String: Any], _ p: ProfilIA) throws -> Data {
        var r = c
        let t = p.parametres.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty {
            guard let x = try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String: Any] else { throw ErreurIA.demandeRefusee(L("ia.parametres_avances_profil_objet_json", "Les paramètres avancés du profil ne sont pas un objet JSON valable.")) }
            for (k, v) in x where !["model", "messages", "contents", "system", "systemInstruction", "stream"].contains(k) {
                if let a = r[k] as? [String: Any], let b = v as? [String: Any] { r[k] = a.merging(b) { $1 } } else { r[k] = v }
            }
        }
        return try JSONSerialization.data(withJSONObject: r)
    }
}

/// OpenAI et tous ceux qui en reprennent le protocole : Mistral, DeepSeek, OpenRouter, LM Studio…
public struct AdaptateurOpenAI: AdaptateurIA {
    /// OpenAI a remplacé `max_tokens` ; les services compatibles l'attendent encore.
    var officiel: Bool
    private func entetes(_ cle: String?) -> [String: String] { cle.map { ["Authorization": "Bearer \($0)"] } ?? [:] }
    public func requeteModeles(_ base: String, cle: String?, suite: String?) throws -> RequeteHTTP { RequeteHTTP(url: try url(base + "/models"), entetes: entetes(cle)) }
    public func lireModeles(_ d: Data) throws -> (modeles: [ModeleIA], suite: String?) {
        let brut = try? JSONSerialization.jsonObject(with: d)
        guard let l = (brut as? [String: Any])?["data"] as? [[String: Any]] ?? brut as? [[String: Any]] else { throw ErreurIA.illisible }
        return (l.compactMap { o in
            guard let id = o["id"] as? String else { return nil }
            var m = ModeleIA(id: id, nom: o["name"] as? String, contexte: (o["context_length"] ?? o["max_context_length"] ?? o["context_window"]) as? Int, sortieMax: o["max_output_tokens"] as? Int)
            if let c = (o["capabilities"] as? [String: Any])?["completion_chat"] as? Bool { m.compatible = c }
            else if let s = (o["architecture"] as? [String: Any])?["output_modalities"] as? [String] ?? o["output_modalities"] as? [String] { m.compatible = s.contains("text") }
            // OpenAI ne décrit pas l'usage de ses modèles : seuls ceux dont le nom dit clairement autre chose sont écartés.
            else if id.range(of: #"embed|whisper|tts|dall-e|image|moderation|realtime|transcribe|audio|sora|video"#, options: [.regularExpression, .caseInsensitive]) != nil { m.compatible = false }
            if let p = o["pricing"] as? [String: Any] {     // OpenRouter : prix par jeton, en texte
                func prix(_ k: String) -> Double? { (p[k] as? String).flatMap(Double.init).flatMap { $0 >= 0 ? $0 * 1_000_000 : nil } }
                m.prixEntree = prix("prompt"); m.prixSortie = prix("completion")
            }
            return m
        }, nil)
    }
    public func requete(_ d: DemandeIA, profil: ProfilIA, base: String, cle: String?) throws -> RequeteHTTP {
        let m: [[String: String]] = [["role": "system", "content": d.systeme]] + d.messages.map { ["role": $0.role == .utilisateur ? "user" : "assistant", "content": $0.texte] }
        let c: [String: Any] = ["model": profil.modele, "messages": m, "stream": false, (officiel ? "max_completion_tokens" : "max_tokens"): profil.sortieMax]
        return RequeteHTTP(url: try url(base + "/chat/completions"), methode: "POST", entetes: entetes(cle), corps: try corps(c, profil), delai: profil.delai)
    }
    public func lire(_ d: Data) throws -> ReponseIA {
        let o = try objet(d)
        if let e = o["error"], !(e is NSNull) { throw ErreurIA.demandeRefusee(ClientIA.message(d)) }
        guard let c = (o["choices"] as? [[String: Any]])?.first, let m = c["message"] as? [String: Any] else { throw ErreurIA.illisible }
        if let r = m["refusal"] as? String, !r.isEmpty { throw ErreurIA.refus(r) }
        // Certains modèles renvoient une liste de blocs, raisonnement compris : seul le texte compte.
        let t = m["content"] as? String ?? (m["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined() ?? ""
        let fin = c["finish_reason"] as? String
        if fin == "content_filter" { throw ErreurIA.refus("") }
        let u = o["usage"] as? [String: Any]
        return ReponseIA(texte: t, entree: u?["prompt_tokens"] as? Int, sortie: u?["completion_tokens"] as? Int, coupee: fin == "length" || fin == "model_length")
    }
}

public struct AdaptateurAnthropic: AdaptateurIA {
    private func entetes(_ cle: String?) -> [String: String] { ["x-api-key": cle ?? "", "anthropic-version": "2026-10-21"] }
    public func requeteModeles(_ base: String, cle: String?, suite: String?) throws -> RequeteHTTP {
        var c = URLComponents(url: try url(base + "/models"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "limit", value: "1000")] + (suite.map { [URLQueryItem(name: "after_id", value: $0)] } ?? [])
        return RequeteHTTP(url: c.url!, entetes: entetes(cle))
    }
    public func lireModeles(_ d: Data) throws -> (modeles: [ModeleIA], suite: String?) {
        let o = try objet(d)
        guard let l = o["data"] as? [[String: Any]] else { throw ErreurIA.illisible }
        return (l.compactMap { x in (x["id"] as? String).map { ModeleIA(id: $0, nom: x["display_name"] as? String, contexte: x["max_input_tokens"] as? Int, sortieMax: x["max_tokens"] as? Int, compatible: true) } }, o["has_more"] as? Bool == true ? o["last_id"] as? String : nil)
    }
    public func requete(_ d: DemandeIA, profil: ProfilIA, base: String, cle: String?) throws -> RequeteHTTP {
        let c: [String: Any] = ["model": profil.modele, "max_tokens": profil.sortieMax, "system": d.systeme, "messages": d.messages.map { ["role": $0.role == .utilisateur ? "user" : "assistant", "content": $0.texte] }]
        return RequeteHTTP(url: try url(base + "/messages"), methode: "POST", entetes: entetes(cle), corps: try corps(c, profil), delai: profil.delai)
    }
    public func lire(_ d: Data) throws -> ReponseIA {
        let o = try objet(d), fin = o["stop_reason"] as? String
        if fin == "refusal" { throw ErreurIA.refus((o["stop_details"] as? [String: Any])?["explanation"] as? String ?? "") }
        guard let c = o["content"] as? [[String: Any]] else { throw ErreurIA.illisible }
        let u = o["usage"] as? [String: Any]
        return ReponseIA(texte: c.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined(), entree: u?["input_tokens"] as? Int, sortie: u?["output_tokens"] as? Int, coupee: fin == "max_tokens" || fin == "model_context_window_exceeded")
    }
}

public struct AdaptateurGemini: AdaptateurIA {
    private func entetes(_ cle: String?) -> [String: String] { ["x-goog-api-key": cle ?? ""] }
    public func requeteModeles(_ base: String, cle: String?, suite: String?) throws -> RequeteHTTP {
        var c = URLComponents(url: try url(base + "/models"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "pageSize", value: "1000")] + (suite.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
        return RequeteHTTP(url: c.url!, entetes: entetes(cle))
    }
    public func lireModeles(_ d: Data) throws -> (modeles: [ModeleIA], suite: String?) {
        let o = try objet(d)
        guard let l = o["models"] as? [[String: Any]] else { throw ErreurIA.illisible }
        return (l.compactMap { x in
            guard let n = x["name"] as? String else { return nil }
            return ModeleIA(id: n.replacingOccurrences(of: "models/", with: ""), nom: x["displayName"] as? String, contexte: x["inputTokenLimit"] as? Int, sortieMax: x["outputTokenLimit"] as? Int, compatible: (x["supportedGenerationMethods"] as? [String])?.contains("generateContent"))
        }, (o["nextPageToken"] as? String).flatMap { $0.isEmpty ? nil : $0 })
    }
    public func requete(_ d: DemandeIA, profil: ProfilIA, base: String, cle: String?) throws -> RequeteHTTP {
        guard let m = profil.modele.replacingOccurrences(of: "models/", with: "").addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._"))) else { throw ErreurIA.modeleIntrouvable("") }
        var g: [String: Any] = ["maxOutputTokens": profil.sortieMax]
        if d.json { g["responseMimeType"] = "application/json" }
        let c: [String: Any] = ["systemInstruction": ["parts": [["text": d.systeme]]], "contents": d.messages.map { ["role": $0.role == .utilisateur ? "user" : "model", "parts": [["text": $0.texte]]] as [String: Any] }, "generationConfig": g]
        return RequeteHTTP(url: try url(base + "/models/\(m):generateContent"), methode: "POST", entetes: entetes(cle), corps: try corps(c, profil), delai: profil.delai)
    }
    public func lire(_ d: Data) throws -> ReponseIA {
        let o = try objet(d)
        if let b = (o["promptFeedback"] as? [String: Any])?["blockReason"] as? String { throw ErreurIA.refus(b) }
        guard let c = (o["candidates"] as? [[String: Any]])?.first else { throw ErreurIA.illisible }
        let fin = c["finishReason"] as? String, parts = (c["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
        let t = parts.filter { $0["thought"] as? Bool != true }.compactMap { $0["text"] as? String }.joined()
        if t.isEmpty, let fin, fin != "STOP", fin != "MAX_TOKENS" { throw ErreurIA.refus(fin) }
        let u = o["usageMetadata"] as? [String: Any]
        return ReponseIA(texte: t, entree: u?["promptTokenCount"] as? Int, sortie: (u?["candidatesTokenCount"] as? Int).map { $0 + (u?["thoughtsTokenCount"] as? Int ?? 0) }, coupee: fin == "MAX_TOKENS")
    }
}

public struct AdaptateurOllama: AdaptateurIA {
    private func entetes(_ cle: String?) -> [String: String] { cle.map { ["Authorization": "Bearer \($0)"] } ?? [:] }
    public func requeteModeles(_ base: String, cle: String?, suite: String?) throws -> RequeteHTTP { RequeteHTTP(url: try url(base + "/api/tags"), entetes: entetes(cle), delai: 10) }
    public func lireModeles(_ d: Data) throws -> (modeles: [ModeleIA], suite: String?) {
        guard let l = try objet(d)["models"] as? [[String: Any]] else { throw ErreurIA.illisible }
        return (l.compactMap { x in
            guard let n = x["model"] as? String ?? x["name"] as? String else { return nil }
            var m = ModeleIA(id: n)
            // Ollama propose aussi des modèles exécutés sur ses serveurs : ils ne sont pas locaux.
            m.distant = (x["remote_host"] as? String)?.isEmpty == false || (x["remote_model"] as? String)?.isEmpty == false || n.hasSuffix("cloud")
            if n.range(of: "embed", options: .caseInsensitive) != nil { m.compatible = false }
            return m
        }, nil)
    }
    public func requete(_ d: DemandeIA, profil: ProfilIA, base: String, cle: String?) throws -> RequeteHTTP {
        // Sans taille de contexte, Ollama tronque les longs textes sans prévenir.
        let besoin = d.jetonsEstimes + profil.sortieMax, contexte = max(8192, (besoin + 4095) / 4096 * 4096)
        var c: [String: Any] = ["model": profil.modele, "stream": false, "options": ["num_ctx": contexte, "num_predict": profil.sortieMax], "messages": [["role": "system", "content": d.systeme]] + d.messages.map { ["role": $0.role == .utilisateur ? "user" : "assistant", "content": $0.texte] }]
        if d.json { c["format"] = "json" }
        return RequeteHTTP(url: try url(base + "/api/chat"), methode: "POST", entetes: entetes(cle), corps: try corps(c, profil), delai: profil.delai)
    }
    public func lire(_ d: Data) throws -> ReponseIA {
        let o = try objet(d)
        guard let t = (o["message"] as? [String: Any])?["content"] as? String else { throw ErreurIA.illisible }
        return ReponseIA(texte: t, entree: o["prompt_eval_count"] as? Int, sortie: o["eval_count"] as? Int, coupee: o["done_reason"] as? String == "length")
    }
}

// MARK: Client
/// Une demande faite à un service, réussie ou non.
public struct UsageIA: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID(), date = Date()
    public var profil: UUID, modele: String, action: String, entree: Int, sortie: Int, cout: Double?, reussi: Bool
    public init(profil: UUID, modele: String, action: String, entree: Int, sortie: Int, cout: Double?, reussi: Bool) { self.profil = profil; self.modele = modele; self.action = action; self.entree = entree; self.sortie = sortie; self.cout = cout; self.reussi = reussi }
}
/// Tient le compte des demandes et applique les limites du profil.
public protocol RegistreUsage: Sendable {
    func autoriser(_ p: ProfilIA, entree: Int) async throws
    func noter(_ u: UsageIA) async
}
public enum LimitesIA {
    /// `usages` : demandes de ce profil depuis le début du mois.
    public static func controler(_ p: ProfilIA, _ usages: [UsageIA], entree: Int, le jour: Date = Date()) throws {
        let c = Calendar.francais, l = usages.filter { $0.profil == p.id && $0.date >= c.mois(jour) }
        let ajd = l.filter { c.isDate($0.date, inSameDayAs: jour) }.count
        if p.appelsParJour > 0, ajd >= p.appelsParJour { throw ErreurIA.limite(L("ia.limite_0_demandes_par_jour", "La limite de {0} demandes par jour de ce profil est atteinte. Vous pouvez la changer dans Paramètres > Intelligence artificielle.", p.appelsParJour)) }
        let jetons = l.reduce(0) { $0 + $1.entree + $1.sortie }
        if p.jetonsParMois > 0, jetons + entree > p.jetonsParMois { throw ErreurIA.limite(L("ia.demande_depasserait_limite_0_jetons", "Cette demande dépasserait la limite de {0} jetons par mois de ce profil ({1} déjà utilisés).", p.jetonsParMois, jetons)) }
        if p.budgetParMois > 0 {
            guard let prevu = p.cout(entree: entree, sortie: p.sortieMax) else { throw ErreurIA.limite(L("ia.budget_fixe_mais_prix_modele", "Un budget est fixé, mais le prix du modèle est inconnu. Indiquez les prix dans le profil, ou retirez le budget.")) }
            let depense = l.compactMap(\.cout).reduce(0, +)
            if depense + prevu > p.budgetParMois { throw ErreurIA.limite(L("ia.demande_pourrait_depasser_budget_mensuel", "Cette demande pourrait dépasser le budget mensuel de ce profil.")) }
        }
    }
}

public struct ClientIA: MoteurIA {
    public var profil: ProfilIA, cle: String?, transport: any TransportHTTP, registre: (any RegistreUsage)?
    /// Attente entre deux essais, remplaçable dans les tests.
    var pause: @Sendable (Double) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }
    public init(profil: ProfilIA, cle: String?, transport: any TransportHTTP, registre: (any RegistreUsage)? = nil) { self.profil = profil; self.cle = cle.flatMap { $0.isEmpty ? nil : $0 }; self.transport = transport; self.registre = registre }

    public var nom: String { "\(profil.description.nom), \(profil.modele)" }
    public var capacite: Int {
        let parDefaut = profil.description.local ? 24_000 : 120_000
        guard let c = profil.contexte else { return parDefaut }
        return max(4000, min(parDefaut, (c - profil.sortieMax) * 3 - 3000))
    }
    private func base() throws -> String {
        let b = try AdresseIA.controler(profil.adresse)
        if profil.description.cleRequise, cle == nil { throw ErreurIA.cleManquante }
        return b
    }

    public func modeles() async throws -> [ModeleIA] {
        let b = try base(), a = profil.description.adaptateur
        var r: [ModeleIA] = [], suite: String?
        for _ in 0..<20 {
            let (l, s) = try a.lireModeles(try await envoyer(try a.requeteModeles(b, cle: cle, suite: suite)))
            r += l; guard let s, s != suite else { break }; suite = s
        }
        return r.sorted { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
    }
    /// Vérifie l'adresse, la clé et le modèle par une vraie demande, très courte.
    public func tester() async throws -> String {
        guard !profil.modele.trimmingCharacters(in: .whitespaces).isEmpty else { throw ErreurIA.modeleIntrouvable(L("ia.aucun_modele_choisi_2", "Aucun modèle choisi.")) }
        let r = try await repondre(DemandeIA(action: "Test", systeme: "Réponds en un mot.", messages: [.init(.utilisateur, "Réponds : OK")]), coupureAcceptee: true)
        return r.texte.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    public func repondre(_ d: DemandeIA) async throws -> ReponseIA { try await repondre(d, coupureAcceptee: false) }
    private func repondre(_ d: DemandeIA, coupureAcceptee: Bool) async throws -> ReponseIA {
        let a = profil.description.adaptateur, q = try a.requete(d, profil: profil, base: try base(), cle: cle)
        try await registre?.autoriser(profil, entree: d.jetonsEstimes)
        do {
            let r = try a.lire(try await envoyer(q))
            let e = r.entree ?? d.jetonsEstimes, s = r.sortie ?? DemandeIA.jetons(r.texte.count)
            await registre?.noter(UsageIA(profil: profil.id, modele: profil.modele, action: d.action, entree: e, sortie: s, cout: profil.cout(entree: e, sortie: s), reussi: true))
            if r.coupee, !coupureAcceptee { throw ErreurIA.coupee }
            guard coupureAcceptee || !r.texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ErreurIA.illisible }
            return r
        } catch {
            if (error as? ErreurIA) != .coupee { await registre?.noter(UsageIA(profil: profil.id, modele: profil.modele, action: d.action, entree: 0, sortie: 0, cout: nil, reussi: false)) }
            throw error
        }
    }

    /// Deux nouveaux essais au plus, seulement si le service est saturé ou en panne.
    private func envoyer(_ q: RequeteHTTP) async throws -> Data {
        var q = q
        if q.corps != nil { q.entetes["Content-Type"] = "application/json" }
        for essai in 0... {
            try Task.checkCancellation()
            let r = try await transport.envoyer(q)
            if (200..<300).contains(r.code) { return r.donnees }
            let m = masquer(Self.message(r.donnees))
            if [429, 500, 502, 503, 504, 529].contains(r.code), essai < 2, (r.attente ?? 0) <= 30 { try await pause(r.attente ?? Double(2 + essai * 4)); continue }
            switch r.code {
            case 401: throw ErreurIA.cleRefusee(m)
            case 402: throw ErreurIA.creditEpuise(m)
            case 403: throw ErreurIA.accesRefuse(m)
            case 404: throw ErreurIA.modeleIntrouvable(m)
            case 408, 504: throw ErreurIA.delai
            case 429: throw ErreurIA.tropDeDemandes(m)
            case 500...: throw ErreurIA.serveur(r.code, m)
            case 300..<400: throw ErreurIA.adresse(L("ia.serveur_renvoie_vers_autre_adresse", "Le serveur renvoie vers une autre adresse. Par sécurité, l'application ne la suit pas : corrigez l'adresse dans le profil."))
            // Gemini répond 400, et non 401, à une clé incorrecte.
            case 400 where m.range(of: "api key|api_key", options: [.regularExpression, .caseInsensitive]) != nil: throw ErreurIA.cleRefusee(m)
            default: throw ErreurIA.demandeRefusee(m)
            }
        }
        throw ErreurIA.illisible
    }
    static func message(_ d: Data) -> String {
        guard let o = try? JSONSerialization.jsonObject(with: d) else { return "" }
        func voir(_ x: Any?) -> String? {
            if let s = x as? String { return s }
            if let l = x as? [Any] { return voir(l.first) }
            guard let o = x as? [String: Any] else { return nil }
            return voir(o["message"]) ?? voir(o["error"]) ?? voir(o["detail"]) ?? voir(o["msg"])
        }
        return String((voir(o) ?? "").prefix(300))
    }
    /// Certains services recopient la clé dans leur message d'erreur : elle ne doit pas s'afficher.
    func masquer(_ s: String) -> String {
        var t = s
        if let cle { t = t.replacingOccurrences(of: cle, with: L("ia.cle_masquee", "(clé masquée)")) }
        return t.replacingOccurrences(of: #"\b(?:sk|key|AIza)[-_A-Za-z0-9*]{8,}"#, with: L("ia.cle_masquee", "(clé masquée)"), options: .regularExpression)
    }
}
