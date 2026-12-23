cd ../..
cat >> Package.swift <<'K'
let keptTests: Set<String> = ["LoomUIPortableTests"]
package.targets.removeAll { $0.type == .test && !keptTests.contains($0.name) }
K
python3 - <<'P'
import subprocess, sys, os
P="Sources/LoomUI/Portable/"
M=[
('ContainerLayout','lock.lock(); style = next; lock.unlock()',''),
('ContainerLayout','        onInstallTokens?(tokens)\n',''),
('ContainerLayout','.bool(always), .bool(forced)]','.bool(always), .bool(false)]'),
('NavigationMotion','replacesStack = plan["replace"] == .bool(true)','replacesStack = plan["animated"] == .bool(true)'),
('NavigationMotion','style = requested ?? (plan["animated"]','style = (plan["animated"]'),
('NavigationMotion','.int(depth), .bool(clearsStack)','.int(depth), .bool(false)'),
('NavigationMotion','.bool(immediate), .bool(always)','.bool(always), .bool(immediate)'),
('NavigationMotion','.bool(opensPrimary), .bool(isMain)]','.bool(opensPrimary), .bool(true)]'),
('NavigationMotion','.bool(requested == .push)','.bool(true)'),
('NavigationMotion','plan["animate"] == .bool(true) ? requested : .none','requested'),
('NavigationMotion','abortsSwipe = plan["abort"] == .bool(true)','abortsSwipe = swiping'),
('NavigationMotion','removesPrevious = plan["remove"] == .bool(true)','removesPrevious = leavesStack'),
('NavigationMotion','if !isInStack {','if isInStack {'),
('NavigationMotion','!animated || keepLeft == 0','keepLeft == 0'),
('NavigationMotion','|| keepLeft == 0 ||','||'),
('NavigationMotion',' || previousKeepLeft() > 0',''),
('NavigationMotion','guard isShown, let style else','guard let style else'),
('NavigationMotion','? .afterCommit : .afterTransition','? .afterTransition : .afterTransition'),
('NavigationMotion','.bool(locked), .bool(showsRoot)','.bool(showsRoot), .bool(locked)'),
('NavigationMotion','guard !isRoot, let index else','guard let index else'),
('NavigationMotion','opensNext && index == depth - 1','index == depth - 1'),
('NavigationMotion','index == depth - 1','index == depth'),
('NavigationMotion','leavesTop && depth < 2 ?','leavesTop && depth < 1 ?'),
('NavigationMotion','$0 + 1 } ?? 1','$0 + 1 } ?? 0'),
('NavigationMotion','map { $0 + 1 }','map { $0 }'),
('NavigationHeaders','case call, audio, additional','case audio, call, additional'),
('NavigationHeaders','height(.audio), height(.call), height(.additional)]','height(.audio), height(.call), .null]'),
('NavigationHeaders','            height(.audio), height(.call)]).frame','            height(.audio), .null]).frame'),
('NavigationHeaders','if stays, previous?.realHeight == realHeight','if previous?.realHeight == realHeight'),
('NavigationHeaders','if stays, previous?.realHeight == realHeight','if stays'),
('NavigationHeaders','height: height, realHeight: realHeight)','height: realHeight, realHeight: realHeight)'),
('NavigationHeaders','? .resized : .entered(replacing: previous)','? .resized : .entered(replacing: nil)'),
('NavigationHeaders','shown.removeValue(forKey: slot)','shown[slot]'),
('NavigationPages','.double(stage.hostWidth)','.double(stage.size.width)'),
('NavigationPages','.double(stage.headerInset), .double(stage.headerOverflow)','.double(stage.headerOverflow), .double(stage.headerInset)'),
('NavigationPages','.bool(page.extendsBehindHeaders), .bool(page.absorbsHeaderOverflow)','.bool(page.absorbsHeaderOverflow), .bool(page.extendsBehindHeaders)'),
('NavigationPages','.double(page.right), .double(page.bottom)','.double(page.bottom), .double(page.right)'),
('NavigationPages','.double(page.keepLeft), .double(top)','.double(0), .double(top)'),
('NavigationPages','.double(page.keepLeft), .double(top)','.double(page.keepLeft), .double(0)'),
('NavigationPages','.bool(fullSlide)','.bool(false)'),
('NavigationPages','placed.origin.x = current.minX\n',''),
('NavigationPages','placed.size.width = current.width\n',''),
('NavigationPages','placed.origin.x = mirrored(placed)','_ = mirrored(placed)'),
('NavigationPages','.double(left), .double(top)]','.double(top), .double(left)]'),
('NavigationPages','reserved.map { .double($0) } ?? .null','.null'),
('NavigationPages','hosted.map { .double($0) } ?? .null','.null'),
('NavigationPages','.bool(rightToLeft)','.bool(false)'),
('NavigationPages','y: -height','y: 0'),
('NavigationPages','columns.leading, columns.trailing','columns.trailing, columns.leading'),
('NavigationPages','.double(rect.minY), .double(offset)','.double(offset), .double(rect.minY)'),
('NavigationPages','.bool(traits.barIsReal)','.bool(false)'),
('NavigationPages','plan["visible"]?.isTruthy == true','true'),
('NavigationBarPlan','.string(status ?? "")','.string(title ?? "")'),
('NavigationBarPlan','actions.map(Value.list) ?? .null','.null'),
('NavigationBarPlan','trailing?.asInt ?? 0) + 1','trailing?.asInt ?? 0)'),
('NavigationBarPlan','max(center?.asInt ?? 0, trailing?.asInt ?? 0)','(center?.asInt ?? 0)'),
('NavigationBarPlan','(hasCenter ? next : 0','(next'),
('NavigationBarPlan','fields["hidden"]?.isTruthy != true, ',''),
('NavigationBarPlan',', rect.width > 0',''),
('NavigationBarPlan','}.min()','}.first'),
('NavigationBarPlan','title.trimmingCharacters(in: .whitespacesAndNewlines)','title'),
('NavigationBarPlan',' || name == identity',''),
('NavigationBarPlan',' || name.contains(".")',''),
('NavigationKeys','[.escape, .submit, .back, .next]','[.escape, .submit, .next, .back]'),
('NavigationKeys','main && self == .escape','self == .escape'),
('NavigationKeys','self == .escape ? .medium','self != .escape ? .medium'),
('NavigationKeys','consumes ? .invoked : forwards ? .invokeNext : nil','forwards ? .invokeNext : nil'),
('NavigationKeys','consumes ? .invoked : forwards ? .invokeNext : nil','consumes ? .invoked : nil'),
('NavigationKeys','return pops ? .invoked : .rejected','return .invoked'),
('NavigationKeys','        goBack()\n        return pops','        return pops'),
('NavigationKeys','early ?? action()','action()'),
('NavigationKeys','result == .rejected, depth > 1','result == .rejected'),
('NavigationKeys','result == .rejected, depth > 1','depth > 1'),
('NavigationSwipe','guard direction == .back else { return false }',''),
('NavigationSwipe','stage.pageIsMoving || ',''),
('NavigationSwipe','|| stage.isCovered ||','||'),
('NavigationSwipe',' || stage.pointerIsClaimed',''),
('NavigationSwipe','if phase == .began, ','if '),
('NavigationSwipe','        stage.announce(self)\n',''),
('NavigationSwipe','guard stage.canGoBack else { return false }',''),
('NavigationSwipe','settle(at: stage.track(distance))','_ = stage.track(distance)'),
('NavigationSwipe','            stage.unlock()\n',''),
('NavigationSwipe','if !stage.isCovered { stage.goBack() }','stage.goBack()'),
('NavigationSwipe','if stage.hasOpenSwipe { stage.abort() }',''),
('NavigationSwipe','stage.settle(animated: animated)','stage.settle(animated: true)'),
('AllocatorRelief','ticket == self.requests','true'),
('AllocatorRelief','            self.release()\n',''),
('AllocatorRelief','schedule(delay)','schedule(0)'),
]
F="NavigationMotionTests|NavigationPagesTests|AllocatorReliefTests"
def run(): return subprocess.run(["swift","test","--filter",F],capture_output=True,text=True)
for f,a,b in M:
    assert open(P+f+".swift").read().count(a)>=1,(f,a)
base=run(); print("BASE",base.returncode,flush=True)
if base.returncode:
    print("\n".join(l for l in (base.stdout+base.stderr).splitlines() if "error" in l)[:6000]); print(base.stdout[-3000:],base.stderr[-2000:]); sys.exit(0)
out=[]
for f,a,b in M:
    p=P+f+".swift"; s=open(p).read()
    open(p,"w").write(s.replace(a,b,1)); r=run(); open(p,"w").write(s)
    t=r.stdout+r.stderr
    k="KILLED" if "XCTAssert" in t or "failed (" in t or "Fatal error" in t or "signal" in t else "BUILD" if "error:" in t else "SURVIVED"
    line=f"MUT {k} {f}: {a!r} -> {b!r}"; print(line,flush=True); out.append(line)
print("MUTSUM",{k:sum(l.startswith("MUT "+k) for l in out) for k in("KILLED","BUILD","SURVIVED")})
open(os.environ["OUT"]+"/mutations.txt","w").write("\n".join(out))
P
