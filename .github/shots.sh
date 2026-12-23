set -u
cd ../..
swift build --build-tests > /dev/null 2>&1
P=Sources/LoomUI/Portable
try() {
  cp "$P/$1" /tmp/keep
  python3 - "$P/$1" "$2" "$3" <<'PY'
import sys
p,a,b=sys.argv[1:]
s=open(p).read()
assert a in s, a
open(p,'w').write(s.replace(a,b,1))
PY
  if swift build --build-tests > /tmp/m.log 2>&1; then
    if swift test --skip-build --filter 'LoomUIPortableTests.(ContextPaintPlan|LayerHostSlotState|PresentationPlan)Tests' > /tmp/m.log 2>&1; then echo "SURVIVED $1: $2 -> $3"; else echo "caught $1: $2 -> $3 | $(grep -oE "'[A-Za-z]+Tests\.[A-Za-z]+' failed" /tmp/m.log | sort -u | tr '\n' ' ')"; fi
  else echo "NOBUILD $1: $2 -> $3"; grep error: /tmp/m.log | head -2; fi
  cp /tmp/keep "$P/$1"
}
C=ContextPaintPlan.swift; L=LayerHostSlotState.swift; R=PresentationPlan.swift
{
if ! swift test --filter LoomUIPortableTests > /tmp/base.log 2>&1; then echo BASELINE-FAILED; grep -E 'error:|failed \(' /tmp/base.log | head; exit 1; fi
grep -E 'Executed [0-9]{3,}' /tmp/base.log | sort -u
try $C 'if bounds.intersects(dirtyRect) {' 'do {'
try $C 'dirtyRect.applying(transform.inverted())' 'dirtyRect'
try $C 'dirtyRect.applying(transform.inverted())' 'dirtyRect.applying(transform)'
try $C 'y: rect.maxY' 'y: rect.minY'
try $C 'canvas.scale(x: 1, y: -1)' 'canvas.scale(x: 1, y: 1)'
try $C 'if let dash = line.dash { canvas.setLine(dash: dash) }' ''
try $C 'canvas.clip(to: shape)' ''
try $L 'guard scale != value else { return false }' ''
try $L 'guard isShown != value else { return false }' ''
try $L 'guard hostFrame != value else { return false }' ''
try $L 'sharesScale && scale > 0' 'scale > 0'
try $L 'sharesScale && scale > 0' 'sharesScale'
try $L 'hostFrame ?? CGRect(origin: .zero, size: size)' 'CGRect(origin: .zero, size: size)'
try $L '+ extra + (time.map { [.double($0)] } ?? [])' '+ (time.map { [.double($0)] } ?? []) + extra'
try $R 'known.host === host' 'known.host != nil'
try $R 'guard let element = shown(route).element else { return false }' 'guard let element = shown(route).element else { return true }'
try $R 'previous.values.filter { differs($0, from: next) } + ' ''
try $R ' + next.values.filter { differs($0, from: previous) }' ''
try $R 'element.forEachDescendant { $0.touched = true }' ''
try $R 'current = element.parent' 'current = nil'
try $R 'guard frame != target else { return .none }' ''
try $R 'guard animation > 0 else { return .jump }' ''
try $R '"easeOut"' '"linear"'
try $R 's.hidden || s.hitThrough' 's.hidden'
try $R 's.hidden || s.hitThrough' 's.hitThrough'
try $R 'if s.clip && !f.contains(p) { return false }' ''
try $R '-e.scrollOffset.y' 'e.scrollOffset.y'
try $R '-e.scrollOffset.x' 'e.scrollOffset.x'
} > "$OUT/mutations.txt" 2>&1
cat "$OUT/mutations.txt"
