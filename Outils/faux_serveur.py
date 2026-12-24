#!/usr/bin/env python3
"""Faux services d'IA, un par protocole, pour vérifier l'application sans compte ni internet."""
import json, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STRUCTURE = json.dumps({"titre": "Formation Python", "enfants": [
    {"type": "chapitre", "titre": "PYTHON", "numero": "1", "enfants": [{"type": "sousChapitre", "titre": "Variables", "numero": "1.1"}, {"type": "sousChapitre", "titre": "Boucles", "numero": "1.2"}]},
    {"type": "chapitre", "titre": "Chapitre fantôme"}]}, ensure_ascii=False)

def reponse(texte):
    if "structure pédagogique" in texte: return "Voici :\n```json\n" + STRUCTURE + "\n```"
    if "extrait repere" in texte: return "Une variable est une étiquette [S1]. Autre source [S99]."
    return "OK"

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def envoyer(self, code, o, **e):
        d = json.dumps(o).encode(); self.send_response(code)
        for k, v in e.items(): self.send_header(k.replace("_", "-"), v)
        self.send_header("Content-Length", str(len(d))); self.end_headers(); self.wfile.write(d)
    def traiter(self):
        corps = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()
        p = self.path.split("?")[0]; s = p.split("/")[1]
        if s == "redirige": return self.envoyer(302, {}, Location="http://127.0.0.1:%d/openai/v1/chat/completions" % self.server.server_port)
        if s == "lent": time.sleep(4); s = "openai"
        cle = {"openai": (self.headers.get("Authorization") or "").replace("Bearer ", ""), "anthropic": self.headers.get("x-api-key"), "gemini": self.headers.get("x-goog-api-key")}.get(s, "cle-essai-0001")
        if cle != "cle-essai-0001":
            return self.envoyer(400 if s == "gemini" else 401, {"error": {"message": "API key not valid: " + (cle or "")}})
        t = reponse(json.dumps(json.loads(corps), ensure_ascii=False)) if corps else ""
        try:
            if self.command == "GET":
                self.envoyer(200, {"openai": {"data": [{"id": "modele-a"}, {"id": "text-embedding-x"}]}, "anthropic": {"data": [{"id": "modele-b", "display_name": "Modèle B"}], "has_more": False},
                    "gemini": {"models": [{"name": "models/modele-c", "supportedGenerationMethods": ["generateContent"]}]}, "ollama": {"models": [{"model": "modele-d:latest"}]}}[s])
            else:
                self.envoyer(200, {"openai": {"choices": [{"message": {"content": t}, "finish_reason": "stop"}], "usage": {"prompt_tokens": 10, "completion_tokens": 5}},
                    "anthropic": {"content": [{"type": "text", "text": t}], "stop_reason": "end_turn", "usage": {"input_tokens": 10, "output_tokens": 5}},
                    "gemini": {"candidates": [{"content": {"parts": [{"text": t}]}, "finishReason": "STOP"}]}, "ollama": {"message": {"content": t}, "done_reason": "stop"}}[s])
        except BrokenPipeError: pass
    do_GET = do_POST = traiter

ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
