set -o pipefail
cd ../..
swift test --filter LoomToolsPortableTests 2>&1 | tee "$RUNNER_TEMP/all.txt" | grep -vE '^\[[0-9]+/|started'; code=$?
grep -E "error:|Executed|' failed" "$RUNNER_TEMP/all.txt" | sort -u > "$OUT/tools.txt"
w=$RUNNER_TEMP/mut; mkdir -p "$w"; P=Sources/LoomTools/Portable
base64 -d <<'B' | gunzip > "$w/Stub.swift"
H4sIAFNuK2sC/+1Y32vbMBB+z19x9KHYNDVxWhgzS8caGBTKHhb2VEpRFaURtWVPktvCmv99J8dx
ZFt2PPbrpX4osaS7++7uu7OuPMlSqeFzmosl0TwVIybyBK7TNJmnSRYzswY/RoCP0niCwioXFLi6
WjKhF5TERHp3oIofEXwTnKZLFmw3fDi9gMs0jUsN5pmviSRUM7lgOiBxtiZokElOVUBToQkXylOl
9OtrqRhmMzi6OyqUbFxghOJLttCSiwdEI1QEXxbb1zHcAc2lShHdldAuSNvtOVpnL9oTalyu+MZs
oAo1lulM8ieiGRSRQkfFV/awj1KhkCgGJg71FY4GZJbGRaA9A6a+/z1PNVsu9vaqHUmeXcsxFwzT
lGAm6hv3cUofdzvV1hMGkoml+qSvUfBSMvIYNWNRxPaZa7oGxeJVY6dQHlRoxhDYliKQTOdSwIrE
ijkETUhQphYHfLf9xlfLq0qjlnld4WZU/7UZtXMzt/N6OD3KEWFqRbdhwmZgnUGHCdiFDOsNk5pw
DTNIyIs3GUPChbcVH6PaIGbiQa99v5ZUhEIxlTd7Mt6igpsi3re1kxzXJ9XK85rHSEv4UBqtJ9uA
oXgerdJd0XoEc8L91jmBfkSQY/WvTbWizhMIK70fHTrMAR8iC415+MqYnEGInhde3RR/0ZNcaDiF
8DZoMLgBuuwN9NERgMoInKCF1rJpP1x08syuDCcyZ60YBFEbQenm+Ts4Pi6CV761nakcCkiWoe+e
XR++83jh39S55fSx7WcPxukgjHZb+Bcgz847YOEBQ7VpxUXLFxQyby5qTv1erW2Hq57odwoUHp91
bnd67fa8DcFuo/6B2G0/H1i49WbsLVmG3eWNsG+E/f+EBRabS9Muq5O+PLab8cxJ7eKrc9BU2J2b
rZYLCA8FejCiUxciC9WhhEqWpE/smijt+QNT4egFtWR01//7aT9tw467RONoVZyY1AYp6iEKfb+D
ShVBd7rCCd4zQrxRTP8UYxu06CyuAXnY9F2jo74ugQX/F/rBQOr0dICBPW/rqn2lbwncm2ucQ6g2
WnR3++kvfJGGOfxbTb7+1rhq7jeH3iTbxTm2mbObjwLX8GKHvWtUC6hrfnROaraMNTtV85dzLq9m
cpXmkrIIdk4QfWgsL+YKhW1zKwpEVTNVdaZE1PgPgBnh+8cnvwS9Gf0E9eiwIgIRAAA=
B
base64 -d <<'B' | gunzip > "$w/Lang.swift"
H4sIAFNuK2sC/0vNK81V8MnPz3XOT0n1ScxLL01MT1WoVkhOLE5VyAGK6yhkFefn6SgU5CRm5inU
cgEAf9qLejEAAAA=
B
base64 -d <<'B' | gunzip > "$w/Doc.swift"
H4sIAFNuK2sC/6WRQW7DIBBF9znFKKtEsnqARJE36apVNz0BsifWKDC0MDS1qty9Q8CO02294fO+
mf8FUULqBF69d0ffPbOEEX4AOTl4Ie5VdyYiiD8jNxAlEA8NnHG8+NA38EV4gesK9LMowMbhDt6n
v3TA7jZGT9LARlJY2DE5Z8J4Bz2KIXvf47dxH3Y+0d5iiEk2jzmfyVg6EfZvC9zCAZhso/0FB7/M
+V+vefDfeoVv9coi2tNT7piRLvtCcq6SvFQypyue9eSVGtkpqvLSRnEVbQvrdfVqJTUnddXXWf0C
IKUCnOUBAAA=
B
for c in CodeLineTests CodeBracketsTests CodeTypingTests CodeMarksTests CodeGutterTests CodeHoverTests; do [ -f Tests/LoomToolsPortableTests/$c.swift ] || continue; sed '/@testable import/d' Tests/LoomToolsPortableTests/$c.swift > "$w/$c.swift"; done
python3 -I - "$w" <<'P'
import glob,re,sys
w=sys.argv[1]; out=[]
for f in sorted(glob.glob(w+'/Code*Tests.swift')):
    c=f.split('/')[-1][:-6]; out.append('testCase(['+','.join('("%s", %s.%s)'%(t,c,t) for t in re.findall(r'func (test\w+)\(\)',open(f).read()))+'])')
open(w+'/main.swift','w').write('import XCTest\nXCTMain(['+',\n'.join(out)+'])\n')
P
cat > "$w/m.py" <<'P'
import subprocess,sys,os
w,P=sys.argv[1:]
N={'T':'CodeTyping.swift','B':'CodeBrackets.swift','L':'CodeLineIndex.swift','S':'CodeLineScanner.swift','M':'CodeMarks.swift','G':'CodeGutter.swift','H':'CodeHover.swift'}
N={k:v for k,v in N.items() if os.path.exists(P+'/'+v)}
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
('T','filled.allSatisfy','filled.contains'),('T','tail.first == " " ? tail.dropFirst() : tail','tail'),('T','.min() ?? 0','.max() ?? 0'),('T','toggled += ending','toggled += "\\n"'),
('T','interpolations[interpolations.count - 1] += 1','break'),('T','if !json && bytes[i] == 40','if bytes[i] == 40'),('T','(json && (byte == 10 || byte == 13))','false'),('T','case 47 where !json','case 47 where true'),('T','while i < bytes.count && bytes[i] != 10 { i += 1 }\n                    guard i < bytes.count else { return .literal }','while i < bytes.count && bytes[i] != 10 { i += 1 }'),('T','return .quoted\n                        }\n                        return .literal','return .literal\n                        }\n                        return .literal'),
('B','[caret - 1, caret]','[caret, caret - 1]'),('B','!ignores(index)','true'),('B','!ignores(other)','true'),('B','unit == bracket ? 1 : -1','-1'),('B','step * reach','step * (reach + 1)'),('B','closer == nil ? -1 : 1','1'),
('L','codeUnit > 127','codeUnit > 9999'),('L','!replacementUnits.contains(10)','true'),('L','< nextStart','<= nextStart'),('L','totalLength + 1','totalLength'),('L','== newLength','!= -1'),('L','starts[i] += delta','starts[i] += 0'),('L','replacementUnits.contains { $0 > 127 }','false'),('L','min(offset, totalLength)','min(offset, totalLength - 1)'),('L','max(1, offset - start + 1)','offset - start'),
('S','result.count < limit','true'),('S','digits == 6 || digits == 8','digits > 0'),('S','byte == 41 || byte == 10','byte == 10'),('S','cur > valueStart else','true else'),('S','byte >= 128, let','byte >= 255, let'),('S','byte == 10 || byte == 92','byte == 10'),
('L','!replacement.contains(where: \\.isNewline), ',''),('L','range.location <= text.length - range.length','true'),
('M','range.location < length','true'),('M','range.location >= 0, ',''),('M','max(1, min(range.length','max(0, min(range.length'),('M','filter { $0.line > 0 }.',''),('M','{ !$0.isError && $1.isError ? $1 : $0 }','{ first, _ in first }'),('M','max(10, box.width)','box.width'),('M','box.maxY - 3','box.maxY - 2'),('M','min(box.maxX, x + Self.step)','x + Self.step'),('M','points.count % 2 == 1','points.count % 2 == 0'),
('M','line.maxX + 12','line.maxX + 10'),('M','end > 0 ? end - 1','end > 0 ? end'),('M','max(line.location, min(','max(0, min('),('M','x + 14 < width - 12','x + 14 < width'),('M','defer { x += 15 }','defer { x += 11 }'),('M','x + 18 < width - 12','x + 18 < width'),('M','defer { x += 21 }','defer { x += 17 }'),('M','x + 48 < width - 8','x + 8 < width'),('M','min(width - x - 10, text + 14)','text + 14'),('M','raw.hasPrefix("sf:")','raw.hasPrefix("sg:")'),('M','!name.isEmpty && ',''),('M',' || $0 == 46',''),
('G','{ $0 || $1 }','{ $1 }'),('G','diagnostics[line] != nil || ',''),('G',' || line == errorLine }',' }'),('G','next > end','next >= end'),('G','&& text.character(at: text.length - 1) != 10',''),('G','(line == errorLine ? true : nil)','nil'),('G','{ $0 ? .error : .warning }','{ _ in .error }'),('G','line == caretLine ? .caret : .plain','.plain'),('G','width: width - 1','width: width'),('G','max(4, row.height - 2)','row.height - 2'),('G','changed.contains(line)','true'),('G','width - 5','45'),('G','row.midY - 3.5','row.minY'),('G','width - size.width - 9','width - size.width'),
('H','mark.isError ? "Compile Error" : "Compiler Warning"','"Compile Error"'),('H','mark.hasQuickFix ? "A quick','true ? "A quick'),('H','max(0, min(range.location, length))','range.location'),('H','max(0, length - max(0, range.location))','length'),('H','shades.isEmpty ? color : ',''),('H','NSMaxRange(range) <= text.length ?','NSMaxRange(range) <= text.length + 9 ?'),('H','unit(range.location - 2)?.isNumber != true','true'),('H','case "$": triggered = true','case "$": triggered = false'),('H','LoomCompletion.isInString(source, at: caret)','true'),('H','count > 0 && ',''),('H','!(count == 1 && first == partial) && ',''),('H','(asked || ','('),('H','!partial.isEmpty || ',''),('H','caret >= range.location','true'),('H','NSMaxRange(range) + 1','NSMaxRange(range)')]
caught=0; total=0
for k,a,b in M:
    if k and k not in N: continue
    if k and a not in src[k]: print('NOT APPLIED',k,a); continue
    d=w+'/o'; os.makedirs(d,exist_ok=True)
    for x,n in N.items(): open(d+'/'+n,'w').write(src[x].replace(a,b,1) if x==k else src[x])
    r=subprocess.run('swiftc -swift-version 5 -Onone %s/main.swift %s/Stub.swift %s/Lang.swift %s/Doc.swift %s/Code*Tests.swift %s/*.swift -o %s/run'%(w,w,w,w,w,d,w),shell=True,capture_output=True,text=True)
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
