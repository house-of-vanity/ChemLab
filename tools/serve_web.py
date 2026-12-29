"""Private-LAN static preview of the exported ChemLab files only."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import argparse, functools
class Handler(SimpleHTTPRequestHandler):
    extensions_map = {**SimpleHTTPRequestHandler.extensions_map, ".wasm": "application/wasm", ".pck": "application/octet-stream"}
    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()
    def list_directory(self, path):
        self.send_error(404)
        return None
if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument("--port",type=int,default=8765)
    parser.add_argument("--bind",default="0.0.0.0")
    parser.add_argument("--directory",type=Path,default=None)
    args=parser.parse_args()
    directory=args.directory.resolve() if args.directory else Path(__file__).resolve().parents[1]/"target"/"web"
    if not (directory/"index.html").is_file():raise SystemExit("Build Web CPU first.")
    print(f"Serving ChemLab export {directory} at {args.bind}:{args.port}",flush=True)
    ThreadingHTTPServer((args.bind,args.port),functools.partial(Handler,directory=str(directory))).serve_forever()

