set -o pipefail
cd ../..
swift test --filter LoomToolsPortableTests 2>&1 | tee "$RUNNER_TEMP/all.txt" | grep -E "error:|Executed|' failed" | sort -u > "$OUT/tools.txt"; code=$?
w=$RUNNER_TEMP/mut; mkdir -p "$w"; P=Sources/LoomTools/Portable
base64 -d <<'B' | gunzip > "$w/Stub.swift"
H4sICBpsK2sAA1N0dWIuc3dpZnQA7Vjfa9swEH7PX3H0odg0NXFaGDNLxxoYFMoeFvZUSlEdpRG1
Zc+S28Ka/30nxVFkW0pSRvdUP4RY0t193/2KLiwvi0rC96LmcyJZwQeU1zlcF0U+LfIyo2oN/gwA
HyHxRAqLmqfAxNWccjlLSUaq4A6E/pLAL87SYk6j9UYIpxdwWRRZo0E90yWpSCppNaMyIlm5JGiQ
ViwVUVpwSRgXgWikX18bxTCZwNHdkVaycoHhgs3pTFaMPyAaLhL4MVu/DuEO0roSBaK74tIFab09
Rev0RQZcDJuVUJmNhFZjmS4r9kQkBe0pJMp/0oetl7RCIigoP7RXGBqoyiLTjg4UmPb+77qQdD7b
2jM7FXl2LWeMUwxTjpFob9xnRfq42TFbT+hIyufim7xGwcuKksek6wvt22cm0yUImi06O1p5ZNAM
IbItJVBRWVccFiQT1CGoXIIyLT/gu80bXy1WRqOs6rbC1aD9bTXox2Zqx3V/eITDw6nl3Y4JOwPb
GbQ/AX3IsN4wqDmTMIGcvASjIeSMB2vxIaqNMsof5DIMW0FFKCmG8mabjLeo4Eb7+7Z1kuH6yKw8
L1mGaQlfGqPtYCswKZ5Hq+mmaAOCMWFh7xxHHgnUWP1LVa2o8wRio/erQ4c6EEJioVEPWyiTE4iR
uWZ1oz+RSc0lnEJ8G3UyuANaPVrE4QBjBE7QQm9ZtR/GvXmmNTeV4UTmrBWFIOkjaGief4LjY+28
5q1PxhCKSFki98Cuj9B5XPMbO7ecHPs8d2AcH4TRbgv/A+TZuQcWHlCpNja5aHFBIfXmSs1xuFNr
n7DpiW62hvGZd9vL2s28D8Fuo30Uq35yqsJtN+NgTkvsLh8J++4gPxJ2b8ICzdSlaRPV0a449pvx
xJna+ldnr6nYH5u1lgvwHXk7olMXIgvVvoBWNC+e6DURMvDoOaQXtILhr//Pvmpq0jb23CU6R01x
YlA7SdF2URyGnlTSmlSCbnTFI7xnxHijcNeoZvq2jO2khbe4DoiDy+OmAv3uXhf8O/SDA1NnRwc4
sOetqdpX+p7AvbrGOYRao4W/24/f8It0GOF/avLtt85Vc7t56E2yX5xDO3M281HkGl5st/tGtSh1
zY/OSc2WsWYnM38553Izk4uirlKawIYEkfvGcj1XCGyba1EgwsxU5kyDqPMPgBrhd49PYQN6NfgL
9eiwIgIRAAA=
B
base64 -d <<'B' | gunzip > "$w/main.swift"
H4sICBpsK2sAA21haW4uc3dpZnQAjVRNa+MwEL3nV5SeWigLe9m74zbFpPlo7dKFpQdhTWIRecZI
44b8+x2Z1A0kin0w1se89zSjpzF1Q45v/qYFeJ7Ib6EM3v2bsExT5UGGd7dhstpsPLBPqUV+L2a/
/7yjYb8G92IQbh9uUtKQs2tLbh0EMv9rEHb/cCRP8EkbztAbDUnYWdAX+KKCMPZTsLSPS4wA90JT
p8qdnGehuKwSJ6fSEpgqBxwXuAI6I85QCAxu/SMtibu0h4kvgHriTlT2cqbGJxsGl7F/A1VWcd44
pqeVBPJSIYKbGdRyP5acT1CvTcfl4+RDSJH4lO/MQN/JSuhrS7KSUg0ZrpVx32rFoZFTn9fnEuTH
O6klL7A5HPKdacLFrxCKSnEWxg4i5IO4SwqJJZQwKWdvtFXLwwqXcb3CI1hgiRQr1w0fQoLdktiX
uIrQXwf9nH4J+yA6B+iSzFADyqPRqwbQTy2Vu1j9x0DPdJ7EFC9mB6GeLHUcIj+L7xmPj0IuvRbZ
4IIMxcsNWcWG0CcO5kh7jAiMhZ90oazrhs90bBuDKUQBp++saxQh5CO4KsnRNA2IyWbGWtAR6kFc
r9DnJzFag5Y836AWh+kZuY+KLFy947HwU70mGI+wc0HXXpaqhlDgwpntNl6vMdBj+/i8n/wH+wi3
ppsGAAA=
B
for c in CodeStructureTests CodeTypingTests; do sed '/@testable import/d' Tests/LoomToolsPortableTests/$c.swift > "$w/$c.swift"; done
cat > "$w/m.py" <<'P'
import subprocess,sys,os
w,P=sys.argv[1:]
N={'T':'CodeTyping.swift','B':'CodeBrackets.swift','L':'CodeLineIndex.swift','S':'CodeLineScanner.swift'}
src={k:open(P+'/'+v).read().replace('import LoomCompiler\n','') for k,v in N.items()}
M=[('','',''),
('T','cursor > 0, cursor','cursor >= 1, cursor - 1'),('T','scalar == "$" || ',''),('T','(next == key || character(text, caret - 1) == " ")','next == key'),
('T','|| $0 == "," || $0 == "."',''),('T','.map { $0.isWhitespace || ','.map { '),('T','(quote && context == .quoted)','quote'),('T','(closes && context == .code)','closes'),
('T','guard context == .code else { return .plain }',''),('T','if freeAfter, let closer','if let closer'),('T','if freeAfter, quote','if quote'),
('T','!head.isEmpty, ',''),('T','head.allSatisfy({ $0 == " " })','true'),('T','max(0, head.count - indent.count)','max(0, head.count - 2)'),
('T','(before == "\\"" && after == "\\"")','false'),('T','character(text, caret + 1) != "\\""','true'),('T','language != .loom || before','before'),('T','return language == .plain || context(in: source, at: caret - 1','return context(in: source, at: caret - 1'),('T','at: caret - 1, language: language) == .code','at: caret - 1, language: language) != .literal'),
('T','== 13 && text','!= 0 && text'),('T','? end : line.location','? end : end'),('T',' || $0 == "\\t" }',' }'),('T','(language == .plain || context(in: source, at: caret, language: language) == .code)','true'),('T','closers.contains(next) else { return (start + indent, nil)','true else { return (start + indent, nil)'),('T','(start + indent).utf16.count','start.utf16.count'),
('T','location = end\n','location = position\n'),('T','needsSeparator = contentsEnd == end','needsSeparator = false'),('T',', !line.hasPrefix("//") {',' {'),('T','if end > contentsEnd { separator =','if end < contentsEnd { separator ='),
('T','quotes < parenthesis + 2','true'),('T','argument + 2','argument'),('T','snippet.hasSuffix(")")','true'),('T','braces + 2','braces'),
('T','!filled.isEmpty && ',''),('T','tail.first == " " ? tail.dropFirst() : tail','tail'),('T','.min() ?? 0','.max() ?? 0'),('T','toggled += ending','toggled += "\\n"'),
('T','interpolations[interpolations.count - 1] += 1','break'),('T','if !json && bytes[i] == 40','if bytes[i] == 40'),('T','(json && (byte == 10 || byte == 13))','false'),('T','case 47 where !json','case 47 where true'),('T','while i < bytes.count && bytes[i] != 10 { i += 1 }\n                    guard i < bytes.count else { return .literal }','while i < bytes.count && bytes[i] != 10 { i += 1 }'),('T','return .quoted\n                        }\n                        return .literal','return .literal\n                        }\n                        return .literal'),
('B','[caret - 1, caret]','[caret, caret - 1]'),('B','!ignores(index)','true'),('B','!ignores(other)','true'),('B','unit == bracket ? 1 : -1','-1'),('B','step * reach','step * (reach + 1)'),('B','closer == nil ? -1 : 1','1'),
('L','codeUnit > 127','codeUnit > 9999'),('L','!replacementUnits.contains(10)','true'),('L','< nextStart','<= nextStart'),('L','totalLength + 1','totalLength'),('L','== newLength','!= -1'),('L','starts[i] += delta','starts[i] += 0'),('L','replacementUnits.contains { $0 > 127 }','false'),('L','min(offset, totalLength)','offset'),('L','max(1, offset - start + 1)','offset - start'),
('S','result.count < limit','true'),('S','digits == 6 || digits == 8','digits > 0'),('S','byte == 41 || byte == 10','byte == 10'),('S','cur > valueStart else','true else'),('S','byte >= 128, let','byte >= 255, let'),('S','byte == 10 || byte == 92','byte == 10')]
caught=0; total=0
for k,a,b in M:
    if k and a not in src[k]: print('NOT APPLIED',k,a); continue
    d=w+'/o'; os.makedirs(d,exist_ok=True)
    for x,n in N.items(): open(d+'/'+n,'w').write(src[x].replace(a,b,1) if x==k else src[x])
    r=subprocess.run('swiftc -swift-version 5 -Onone %s/main.swift %s/Stub.swift %s/Code*Tests.swift %s/*.swift -o %s/run'%(w,w,w,d,w),shell=True,capture_output=True,text=True)
    if r.returncode: print('NO BUILD',k,a,[l for l in (r.stdout+r.stderr).splitlines() if 'error:' in l][:1]); continue
    try: ok=subprocess.run([w+'/run'],capture_output=True,timeout=60).returncode==0
    except subprocess.TimeoutExpired: ok=False
    if not k: print('unchanged code passes:',ok); continue
    total+=1; caught+=not ok
    if ok: print('PASSED',k,repr(a),'->',repr(b))
print('caught',caught,'of',total)
P
python3 -I "$w/m.py" "$w" "$P" | tee "$OUT/breaks.txt"
exit $code
