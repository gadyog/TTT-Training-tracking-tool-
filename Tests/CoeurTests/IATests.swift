import XCTest
@testable import Coeur

/// Faux service : renvoie les réponses prévues et garde les demandes reçues.
final class FauxTransport: TransportHTTP, @unchecked Sendable {
    var reponses: [ReponseHTTP], recues: [RequeteHTTP] = [], erreur: Error?
    init(_ r: [(Int, String)]) { reponses = r.map { ReponseHTTP(code: $0.0, donnees: Data($0.1.utf8)) } }
    func envoyer(_ r: RequeteHTTP) async throws -> ReponseHTTP { recues.append(r); if let erreur { throw erreur }; return reponses.count > 1 ? reponses.removeFirst() : reponses[0] }
}
final class FauxRegistre: RegistreUsage, @unchecked Sendable {
    var usages: [UsageIA] = []
    func autoriser(_ p: ProfilIA, entree: Int) async throws { try LimitesIA.controler(p, usages, entree: entree) }
    func noter(_ u: UsageIA) async { usages.append(u) }
}

final class IATests: XCTestCase {
    func client(_ id: String, _ r: [(Int, String)], cle: String? = "sk-secret-123456789", modele: String = "m1", registre: FauxRegistre? = nil) -> (ClientIA, FauxTransport) {
        var p = ProfilIA(fournisseur: .trouver(id)); p.modele = modele
        if id == "personnalise" { p.adresse = "https://ia.exemple.com/v1/" }
        let t = FauxTransport(r)
        var c = ClientIA(profil: p, cle: cle, transport: t, registre: registre); c.pause = { _ in }
        return (c, t)
    }
    func corps(_ r: RequeteHTTP) -> [String: Any] { (try? JSONSerialization.jsonObject(with: r.corps ?? Data())) as? [String: Any] ?? [:] }
    let demande = DemandeIA(action: "Essai", systeme: "Règles", messages: [.init(.utilisateur, "Bonjour")])
    static let ok: [String: String] = [
        "openai": #"{"choices":[{"message":{"role":"assistant","content":"Salut"},"finish_reason":"stop"}],"usage":{"prompt_tokens":5,"completion_tokens":2}}"#,
        "anthropic": #"{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"Salut"}],"stop_reason":"end_turn","usage":{"input_tokens":5,"output_tokens":2}}"#,
        "gemini": #"{"candidates":[{"content":{"role":"model","parts":[{"text":"Salut"}]},"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":5,"candidatesTokenCount":2}}"#,
        "ollama": #"{"message":{"role":"assistant","content":"Salut"},"done":true,"done_reason":"stop","prompt_eval_count":5,"eval_count":2}"#,
    ]
    func reponse(_ f: FournisseurIA) -> String { Self.ok[f.protocole.rawValue]! }

    /// Chaque fournisseur : bonne adresse, bon en-tête, bonne lecture. Couvre aussi le changement de fournisseur.
    func testTousLesFournisseurs() async throws {
        let attendu = ["openai": "https://api.openai.com/v1/chat/completions", "anthropic": "https://api.anthropic.com/v1/messages", "gemini": "https://generativelanguage.googleapis.com/v1beta/models/m1:generateContent", "mistral": "https://api.mistral.ai/v1/chat/completions", "deepseek": "https://api.deepseek.com/chat/completions", "openrouter": "https://openrouter.ai/api/v1/chat/completions", "personnalise": "https://ia.exemple.com/v1/chat/completions", "ollama": "http://localhost:11434/api/chat", "lmstudio": "http://localhost:1234/v1/chat/completions", "serveurlocal": "http://localhost:8080/v1/chat/completions"]
        XCTAssertEqual(Set(attendu.keys), Set(FournisseurIA.tous.map(\.id)))
        for f in FournisseurIA.tous {
            let (c, t) = client(f.id, [(200, reponse(f))], cle: f.local ? nil : "sk-secret-123456789")
            let r = try await c.repondre(demande)
            XCTAssertEqual(r.texte, "Salut", f.id); XCTAssertEqual(r.entree, 5); XCTAssertEqual(r.sortie, 2)
            let q = t.recues[0]
            XCTAssertEqual(q.url.absoluteString, attendu[f.id]); XCTAssertFalse(q.url.absoluteString.contains("secret"))
            switch f.protocole {
            case .anthropic: XCTAssertEqual(q.entetes["x-api-key"], "sk-secret-123456789"); XCTAssertNotNil(q.entetes["anthropic-version"]); XCTAssertEqual(corps(q)["system"] as? String, "Règles")
            case .gemini: XCTAssertEqual(q.entetes["x-goog-api-key"], "sk-secret-123456789"); XCTAssertNotNil(corps(q)["systemInstruction"])
            case .openai: XCTAssertEqual(q.entetes["Authorization"], f.local ? nil : "Bearer sk-secret-123456789"); XCTAssertEqual(corps(q)[f.id == "openai" ? "max_completion_tokens" : "max_tokens"] as? Int, c.profil.sortieMax)
            case .ollama: XCTAssertEqual((corps(q)["options"] as? [String: Any])?["num_ctx"] as? Int, 8192); XCTAssertEqual(corps(q)["stream"] as? Bool, false)
            }
            XCTAssertEqual(c.profil.envoieDehors, !f.local, f.id)
        }
    }
    func testListeDesModeles() async throws {
        let openai = try await client("openai", [(200, #"{"data":[{"id":"gpt-x"},{"id":"text-embedding-3"}]}"#)]).0.modeles()
        XCTAssertNil(openai.first { $0.id == "gpt-x" }!.compatible); XCTAssertEqual(openai.first { $0.id == "text-embedding-3" }!.compatible, false)
        let mistral = try await client("mistral", [(200, #"[{"id":"a","capabilities":{"completion_chat":true},"max_context_length":32000},{"id":"b","capabilities":{"completion_chat":false}}]"#)]).0.modeles()
        XCTAssertEqual(mistral.map(\.compatible), [true, false]); XCTAssertEqual(mistral[0].contexte, 32000)
        let routeur = try await client("openrouter", [(200, #"{"data":[{"id":"x/y","name":"Y","context_length":1000,"pricing":{"prompt":"0.000002","completion":"0.00001"},"architecture":{"output_modalities":["text"]}}]}"#)]).0.modeles()
        XCTAssertEqual(routeur[0].prixEntree!, 2, accuracy: 1e-9); XCTAssertEqual(routeur[0].prixSortie!, 10, accuracy: 1e-9)
        let (g, tg) = client("gemini", [(200, #"{"models":[{"name":"models/g1","supportedGenerationMethods":["generateContent"]}],"nextPageToken":"p2"}"#), (200, #"{"models":[{"name":"models/e1","supportedGenerationMethods":["embedContent"]}]}"#)])
        let gemini = try await g.modeles()
        XCTAssertEqual(gemini.map(\.id), ["e1", "g1"]); XCTAssertEqual(gemini.map(\.compatible), [false, true]); XCTAssertEqual(tg.recues.count, 2)
        // Un modèle Ollama exécuté sur internet n'est pas présenté comme local.
        let ollama = try await client("ollama", [(200, #"{"models":[{"model":"llama3:8b"},{"model":"gros:cloud","remote_host":"https://ollama.com"}]}"#)], cle: nil).0.modeles()
        XCTAssertEqual(ollama.first { $0.id == "gros:cloud" }!.distant, true); XCTAssertEqual(ollama.first { $0.id == "llama3:8b" }!.distant, false)
        var p = ProfilIA(fournisseur: .trouver("ollama")); p.modeleDistant = true; XCTAssertTrue(p.envoieDehors)
    }
    func echec(_ id: String, _ code: Int, _ corps: String, cle: String? = "sk-secret-123456789") async -> ErreurIA? {
        do { _ = try await client(id, [(code, corps)], cle: cle).0.repondre(demande); return nil } catch { return error as? ErreurIA }
    }
    func testCleInvalideJamaisAffichee() async {
        for (id, code, corps) in [("openai", 401, #"{"error":{"message":"Incorrect API key provided: sk-secret-123456789"}}"#), ("anthropic", 401, #"{"error":{"type":"authentication_error","message":"invalid x-api-key"}}"#), ("gemini", 400, #"{"error":{"message":"API key not valid. Please pass a valid API key."}}"#), ("mistral", 401, #"{"detail":"Unauthorized"}"#)] {
            guard case .cleRefusee(let m)? = await echec(id, code, corps) else { XCTFail(id); continue }
            XCTAssertFalse(m.contains("secret"), id)
        }
        let sans = await echec("openai", 200, "{}", cle: nil); XCTAssertEqual(sans, .cleManquante)
        // Clé partiellement masquée par le service lui-même.
        XCTAssertFalse(client("openai", []).0.masquer("key sk-abcd********wxyz is bad").contains("wxyz"))
    }
    func testAutresErreurs() async throws {
        let introuvable = await echec("openai", 404, #"{"error":{"message":"no model"}}"#); XCTAssertEqual(introuvable, .modeleIntrouvable("no model"))
        let credit = await echec("deepseek", 402, "{}"); XCTAssertEqual(credit, .creditEpuise(""))
        let html = await echec("openai", 200, "<html>"); XCTAssertEqual(html, .illisible)
        let coupe = await echec("anthropic", 200, #"{"content":[{"type":"text","text":"a"}],"stop_reason":"max_tokens"}"#); XCTAssertEqual(coupe, .coupee)
        guard case .adresse? = await echec("openai", 302, "") else { return XCTFail() }
        guard case .refus? = await echec("anthropic", 200, #"{"content":[],"stop_reason":"refusal","stop_details":{"explanation":"non"}}"#) else { return XCTFail() }
        // Service saturé : nouvel essai, puis réussite.
        let (c, t) = client("openai", [(529, "{}"), (200, Self.ok["openai"]!)])
        let r = try await c.repondre(demande); XCTAssertEqual(r.texte, "Salut"); XCTAssertEqual(t.recues.count, 2)
        let (k, u) = client("openai", [(429, "{}")]); do { _ = try await k.repondre(demande); XCTFail() } catch { XCTAssertEqual(error as? ErreurIA, .tropDeDemandes("")) }; XCTAssertEqual(u.recues.count, 3)
    }
    func testAnnulation() async {
        let (c, t) = client("openai", [(200, Self.ok["openai"]!)]), d = demande
        let tache = Task { try await Task.sleep(nanoseconds: 50_000_000); return try await c.repondre(d) }
        tache.cancel()
        do { _ = try await tache.value; XCTFail() } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(t.recues.count, 0)
    }
    func testAdresses() throws {
        XCTAssertEqual(try AdresseIA.controler(" https://a.fr/v1/ "), "https://a.fr/v1"); XCTAssertNoThrow(try AdresseIA.controler("http://127.0.0.1:1234"))
        for x in ["", "a.fr", "http://a.fr", "http://192.168.1.5:11434", "https://moi:cle@a.fr", "https://a.fr/v1?key=x", "file:///etc", "http://localhost.pirate.com"] { XCTAssertThrowsError(try AdresseIA.controler(x), x) }
    }
    func testLimitesEtCouts() async throws {
        let g = FauxRegistre(); var (c, _) = client("openai", [(200, Self.ok["openai"]!)], registre: g)
        c.profil.appelsParJour = 2; c.profil.prixEntree = 2; c.profil.prixSortie = 10
        _ = try await c.repondre(demande); _ = try await c.repondre(demande)
        XCTAssertEqual(g.usages[0].cout!, 0.00003, accuracy: 1e-9)
        do { _ = try await c.repondre(demande); XCTFail() } catch { guard case .limite? = error as? ErreurIA else { return XCTFail() } }
        c.profil.appelsParJour = 0; c.profil.budgetParMois = 0.01
        do { _ = try await c.repondre(demande); XCTFail() } catch { guard case .limite? = error as? ErreurIA else { return XCTFail() } }
        c.profil.budgetParMois = 100; _ = try await c.repondre(demande)
        c.profil.prixEntree = nil; do { _ = try await c.repondre(demande); XCTFail() } catch {}
        c.profil.budgetParMois = 0; c.profil.jetonsParMois = 10; do { _ = try await c.repondre(demande); XCTFail() } catch {}
    }
    func testParametresPropres() async throws {
        var (c, t) = client("gemini", [(200, Self.ok["gemini"]!)])
        c.profil.parametres = #"{"generationConfig":{"temperature":0.2},"contents":"piège"}"#
        _ = try await c.repondre(demande)
        let g = corps(t.recues[0])["generationConfig"] as? [String: Any]
        XCTAssertEqual(g?["temperature"] as? Double, 0.2); XCTAssertNotNil(g?["maxOutputTokens"]); XCTAssertNotNil(corps(t.recues[0])["contents"] as? [Any])
        c.profil.parametres = "pas du json"; do { _ = try await c.repondre(demande); XCTFail() } catch {}
        // Un profil enregistré ne contient jamais la clé.
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(c.profil), as: UTF8.self).contains("secret"))
    }

    // MARK: Conversation
    func testCitationsVerifiees() {
        let d = UUID(), p = [Passage(repere: "S1", origine: Origine(document: d, page: 4), document: "Cours.pdf", texte: "…"), Passage(repere: "S2", origine: Origine(document: d, page: 5), document: "Cours.pdf", texte: "…")]
        let r = AssistantFormation.controler("Une classe est un modèle [S1, S2]. Voir aussi [S9] et la page 88.", passages: p)
        XCTAssertEqual(r.citations.map(\.libelle), ["Cours.pdf, page 4", "Cours.pdf, page 5"]); XCTAssertFalse(r.texte.contains("S9"))
        XCTAssertTrue(r.avertissement!.contains("88")); XCTAssertTrue(r.avertissement!.contains("retirée"))
        XCTAssertNotNil(AssistantFormation.controler("Réponse", passages: []).avertissement); XCTAssertNil(AssistantFormation.controler("Oui [S1].", passages: p).avertissement)
    }
    func testPassagesChoisisDansLaPortee() {
        let d = UUID(); func page(_ n: Int, _ t: String) -> PageTexte { PageTexte(origine: Origine(document: d, page: n), lignes: [LigneSource(t)]) }
        let pages = [page(1, "Sommaire du cours"), page(2, "Les variables en Python"), page(3, "L'héritage entre classes"), page(4, "L'héritage multiple")]
        let r = AssistantFormation.passages("Qu'est-ce que l'héritage ?", pages: pages, noms: [d: "C"], budget: 25, portee: [d: 1...3])
        XCTAssertEqual(r.map(\.origine.page), [3])
        let q = AssistantFormation.demande("Et ensuite ?", sujet: "X", plan: [], passages: r, historique: [.init(role: .utilisateur, texte: "a"), .init(role: .assistant, texte: "b [S1]"), .init(role: .utilisateur, texte: "orpheline")])
        XCTAssertEqual(q.messages.map(\.role), [.utilisateur, .assistant, .utilisateur]); XCTAssertFalse(q.messages[1].texte.contains("S1"))
    }

    // MARK: Analyse et organisation par l'IA
    func testAnalyseParIA() async throws {
        let d = UUID()
        let lignes = [("CHAPITRE 1 - PYTHON", 1), ("Variables", 2), ("Exercice : compter", 3)].map { t, p in var l = LigneSource(t); l.origine = Origine(document: d, page: p); return l }
        let json = #"Voici : {"titre":"Cours","enfants":[{"type":"chapitre","titre":"PYTHON","numero":"1","enfants":[{"type":"sousChapitre","titre":"Variables"},{"type":"exercice","titre":"compter"},{"type":"lecon","titre":"Les réseaux de neurones"}]}]}"#
        let texte = String(decoding: try JSONSerialization.data(withJSONObject: ["choices": [["message": ["content": json], "finish_reason": "stop"]]]), as: UTF8.self)
        let p = try await AnalyseurIA(moteur: client("mistral", [(200, texte)]).0).lot(lignes)
        XCTAssertEqual(p.plat.map { $0.noeud.origines.first?.page }, [1, 2, 3, nil]); XCTAssertEqual(p.noeuds[0].numero, "1")
        XCTAssertEqual(p.doutes.map(\.titre), ["Les réseaux de neurones"])       // inventé : signalé, sans fausse source
        do { _ = try ControleIA.structure(reponse: "désolé", source: lignes); XCTFail() } catch {}
    }
    func testOrganisationParIA() throws {
        let p = ProgrammeImporte(titre: "F", noeuds: [NoeudImport(type: .chapitre, titre: "Python", enfants: [NoeudImport(type: .lecon, titre: "Listes")]), NoeudImport(type: .chapitre, titre: "Objets")])
        let m = try OrganisateurIA.lire(#"{"actions":[{"element":"E2","action":"deplacer","sous":"E3","raison":"r"},{"element":"E1","action":"tags","tags":["Python"]},{"element":"E99","action":"renommer","titre":"x"},{"element":"E3","action":"supprimer"},{"element":"E3","action":"deplacer","sous":"E2"}]}"#, pour: p)
        XCTAssertEqual(m.map(\.nature), [.rattachement, .tags]); XCTAssertTrue(m.allSatisfy { $0.auteur == .ia && $0.etat == .enAttente })
        let r = p.avec(m); XCTAssertEqual(r.noeuds[1].enfants.map(\.titre), ["Listes"]); XCTAssertEqual(r.nombre, p.nombre)
    }
}
