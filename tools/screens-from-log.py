#!/usr/bin/env python3
"""Pull the native screenshots out of a screens-job log into docs/swift/screens/native/.

  gh api repos/<owner>/<repo>/actions/jobs/<job id>/logs > screens.log
  python3 tools/screens-from-log.py screens.log
"""
import sys, re, base64, os
log = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "swift", "screens", "native")
os.makedirs(out, exist_ok=True)
cur=None; buf=[]
for line in open(log, errors='replace'):
    line=line.rstrip('\n').replace('\ufeff', '')
    body=line[29:] if re.match(r'^\d{4}-\d\d-\d\dT', line) else line
    m=re.match(r'----- SCREENSHOT (\S+) (BEGIN|END) -----', body)
    if m:
        if m.group(2)=='BEGIN': cur=m.group(1) if m.group(1).startswith(('figures/', 'curtain/')) else os.path.basename(m.group(1)); buf=[]
        else:
            data=base64.b64decode(''.join(buf))
            ext='png' if data[:4]==b'\x89PNG' else 'mp4' if data[4:8]==b'ftyp' else 'jpg'
            # Figure contact sheets (figures/<name>) go beside the web's, in docs/swift/screens/figures/;
            # the launch curtain's frames and film (curtain/<name>) in docs/swift/screens/curtain/.
            dest=os.path.join(out,'..',cur+'.'+ext) if cur.startswith(('figures/', 'curtain/')) else os.path.join(out,cur+'.'+ext)
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            open(dest,'wb').write(data); print(cur, ext, len(data)); cur=None
    elif cur: buf.append(body.strip())
