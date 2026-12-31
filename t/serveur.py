# Faux depot : C:\depot\version.txt, C:\depot\source\, C:\depot\faux_hash
import http.server,io,os,zipfile,hashlib
R=r'C:\depot'
def prog(): return open(R+r'\source\InstallationPC.ps1','rb').read()
def archive():
    b=io.BytesIO(); z=zipfile.ZipFile(b,'w')
    for d,_,fs in os.walk(R+r'\source'):
        for f in sorted(fs):
            p=os.path.join(d,f); i=zipfile.ZipInfo('InstallationPC-main/'+os.path.relpath(p,R+r'\source').replace('\\','/')); z.writestr(i,open(p,'rb').read())
    z.close(); return b.getvalue()
class H(http.server.BaseHTTPRequestHandler):
    def env(self,c,b,**h):
        self.send_response(c); [self.send_header(k,v) for k,v in h.items()]; self.send_header('Content-Length',str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        v=open(R+r'\version.txt').read().strip(); p=self.path; open(R+r'\acces.txt','a').write(p+'\n')
        if p.endswith('/releases/latest'):   # l'API : le programme la lit, les modes sans fenetre suivent une redirection
            import json; u='http://127.0.0.1:8099/x/InstallationPC/releases/download/v'+v+'/'
            self.env(200,json.dumps({'tag_name':'v'+v,'assets':[{'name':n,'browser_download_url':u+n} for n in ('InstallationPC.ps1','InstallationPC.ps1.sha256')]}).encode())
        elif 0: self.send_response(302); self.send_header('Location',p.replace('latest','tag/v'+v)); self.send_header('Content-Length','0'); self.end_headers()
        elif '/raw/' in p: self.env(200,prog())
        elif '/releases/tag/' in p: self.env(200,b'page')
        elif p.endswith('.sha256'): self.env(200,(('0'*64) if os.path.exists(R+r'\faux_hash') else hashlib.sha256(prog()).hexdigest()).encode())
        elif '/releases/download/' in p: self.env(200,prog())
        elif p.endswith('.zip'):
            b=archive(); e='"'+hashlib.sha256(b).hexdigest()+'"'
            if self.headers.get('If-None-Match')==e: self.send_response(304); self.end_headers()
            else: self.env(200,b,ETag=e)
        else: self.env(404,b'')
    def log_message(self,*a): pass
http.server.ThreadingHTTPServer(('127.0.0.1',8099),H).serve_forever()
