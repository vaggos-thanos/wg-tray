"""Bundle static text for a Workers module upload without npm dependencies."""
from pathlib import Path
import json
here=Path(__file__).resolve().parent
src=(here/'worker.mjs').read_text()
for symbol,path in [('html','./index.html'),('pem','../release/public-key.pub')]:
    src=src.replace(f"import {symbol} from '{path}';",f"const {symbol}="+json.dumps((here/path).read_text())+";")
print(src)
