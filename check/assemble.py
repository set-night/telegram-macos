from pathlib import Path
import hashlib, re, subprocess, sys
from pathlib import PurePosixPath

def git(*args):
    return subprocess.check_output(['git',*args])
def at(sha, path):
    mode=git('ls-tree',sha,'--',path).decode().split()[0]
    assert mode=='100644', (mode,path)
    return git('show',sha+':'+path)
def oid(sha, path):
    return git('rev-parse','--verify',sha+':'+path).decode().strip()
def read(sha,path):
    return at(sha,path).decode()
def trunc(s,start,end):
    a=s.index(start)
    return s[a:s.index(end,a)]
def method(s,start):
    a=s.index(start)
    i=s.index('{',a)
    n=1
    while n:
        i+=1
        n += (s[i]=='{')-(s[i]=='}')
    return s[a:i+1]
root=Path(sys.argv[1])
root.mkdir(parents=True,exist_ok=False)
base='7610f8e0bd6800fab07f9d5fd68c7fb39210ff30'
assert git('write-tree').decode().strip()==base
swift='3b61cf56557a2160e5970203b237fe5340559d88'
prior='0fd0ec6771a47b347bbd8aaf64da848b1696f2bd'
def write(name, text):
    p=root/name
    p.parent.mkdir(exist_ok=True,parents=True)
    p.write_bytes(text if isinstance(text,bytes) else text.encode())
def copy(path,dst):
    b=at(base,path)
    write(dst+'/'+PurePosixPath(path).name,b)
    assert (root/dst/PurePosixPath(path).name).read_bytes()==b
    print(oid(base,path),path)
def extractmodule(sha,path,dest,tree,count):
    assert oid(sha,path)==tree
    items=git('ls-tree','--name-only',tree).decode().splitlines()
    assert len(items)==count
    for name in items:
        assert re.fullmatch(r'[-A-Za-z0-9_+.]+\.swift',name),name
        write('Sources/'+dest+'/'+name,at(sha,path+'/'+name))
    print(dest,tree,count)
extractmodule(swift,'packages/LockdownHarness/Sources/SwiftSignalKit','SwiftSignalKit','d9f5667154f9ce3d5f15185d8af7304a94478dd0',26)
extractmodule(base,'packages/PlatformServices/Sources/PlatformServices','PlatformServices','4b5e37021f538959ba4c791d982c5c133125aeba',69)
assert oid(prior,'packages/PortableProbe')=='15c9b634205025ee0b3ebeeb449add588f777638'
write('Package.swift',read(base,'packages/HostedRows/Package.swift').splitlines()[0]+'''
import PackageDescription
let package = Package(
    name: "HostedRowChecks", platforms: [.macOS(.v12)],
    targets: [
        .target(name: "PlatformServices"),
        .target(name: "SwiftSignalKit"),
        .target(name: "ColorPalette", dependencies: ["PlatformServices"]),
        .target(name: "TelegramTheme", dependencies: ["ColorPalette"]),
        .target(name: "LoomAppKit"),
        .target(name: "LoomUI"),
        .target(name: "HostedRows", dependencies: ["PlatformServices", "SwiftSignalKit", "ColorPalette", "TelegramTheme", "LoomAppKit"]),
        .target(name: "ChatCore", dependencies: ["HostedRows", "LoomUI"]),
        .target(name: "ChatUI", dependencies: ["ChatCore", "HostedRows", "LoomAppKit", "SwiftSignalKit"]),
        .testTarget(name: "RowTests", dependencies: ["ChatCore", "HostedRows", "ChatUI", "PlatformServices", "LoomUI", "SwiftSignalKit", "LoomAppKit"])
    ]
)
''')
write('Sources/ColorPalette/Stand.swift','''import PlatformServices
public struct ColorPalette {
    public init() {}
    public let background = PlatformColor(red: 0, green: 0, blue: 0)
}
''')
write('Sources/TelegramTheme/Stand.swift','''import ColorPalette
public struct Presentation { public let colors = ColorPalette() }
public let presentation = Presentation()
''')
write('Sources/LoomUI/Stand.swift','public final class LoomView {}\n')
write('Sources/LoomAppKit/Stand.swift','public final class ContextMenuItem { public init() {} }\n')
write('Sources/HostedRows/View.swift','''import Foundation
public final class HostedRowView { public init?(frame: CGRect) {} }
''')
copy('packages/FoundationUtils/Sources/FoundationUtils/StringExtensions.swift','Sources/LoomAppKit')
for name in ('HostedRowItem','HostedRowResizeAnchor'):
    copy('packages/HostedRows/Sources/HostedRows/'+name+'.swift','Sources/HostedRows')
copy('packages/ChatUI/Sources/ChatUI/ChatLoomRefusedRows.swift','Sources/ChatUI')
copy('packages/ChatUI/Sources/ChatUI/ChatCoreExports.swift','Sources/ChatUI')
copy('packages/ChatUI/Tests/ChatUITests/ChatHistoryStickRowTests.swift','Tests/RowTests')
s=read(base,'packages/ChatCore/Sources/ChatCore/ChatHistoryHostedRows.swift')
write('Sources/ChatCore/StickItem.swift',s.split('public protocol ChatHistoryGroupResolver:')[0])
s=read(base,'packages/ChatUI/Sources/ChatUI/ChatLoomHistoryStickyHeaders.swift')
match=method(s,'private extension HostedRowItem {')
find=method(s,'    static func stickRows(in items:')
assert 'rowClass.matchesStickyClass(items[$0])' in find and 'item is Self' in match
write('Sources/ChatUI/Sticky.swift','import Foundation\nimport HostedRows\n'+match+'\nstruct ChatLoomStickyHeaderLayout {\n'+find+'\n}\n')
prefix='packages/PortableProbe/'
types=read(prior,prefix+'Sources/PortableProbe/Stand-ins.swift')
models=trunc(types,'struct MessageId {','public enum KeyHandlerResult {')
assert 'isSelectable' not in models
write('Sources/ChatUI/MessageFixture.swift','import HostedRows\n'+models)
source=read(base,'packages/ChatCore/Sources/ChatCore/ChatHistoryRowActions.swift')
assert 'import Quartz' not in source and 'isSelectable: row.isSelectable,' in source
menu=method(source,'{ [weak row] _, local in row?.menuItems(in: local)')
assert menu=='{ [weak row] _, local in row?.menuItems(in: local) ?? .single([]) }'
write('Sources/ChatUI/Access.swift','''import Foundation
import HostedRows
import LoomAppKit
import SwiftSignalKit
func selection(_ row: any ChatHistoryMessageRow) -> Bool { row.isSelectable }
func makeMenu(_ row: any ChatHistoryMessageRow) -> (CGFloat, CGPoint) -> Signal<[ContextMenuItem], NoError> {
    return '''+menu+'''
}
''')
probe=read(prior,prefix+'Tests/PortableProbeTests/ProbeTests.swift')
methods=trunc(probe,'    func testRowsCompareByStableIdOnlyWhenAsked','    func testPlainModelsLiveInViewAndPointerTables')
assert methods.count('    func test')==5
write('Tests/RowTests/Identity.swift','''import AppKit
import Quartz.ImageKit
import SwiftSignalKit
import LoomAppKit
import HostedRows
import ChatCore
import XCTest
@testable import ChatUI

'''+trunc(probe,'private final class MessageRow:', 'private final class PlainModel')+'''private final class Choice: HostedRowItem, ChatHistoryMessageRow {
    var allowed = false
    let messages: [Message] = []
    override var isSelectable: Bool { allowed }
    override func menuItems(in location: NSPoint) -> Signal<[ContextMenuItem], NoError> { .single([ContextMenuItem()]) }
}

final class IdentityTests: XCTestCase {
'''+methods+'''    func testSelectionWithAndWithoutTheImageKitCategory() {
        let item = Choice(.zero)
        let row: any ChatHistoryMessageRow = item
        for expected in [false, true, false] {
            item.allowed = expected
            XCTAssertEqual(row.isSelectable, expected)
            XCTAssertEqual(selection(row), expected)
        }
    }
    func testWeakSignalAndMenuDoNotRetainRows() {
        var live: Choice? = Choice(.zero)
        let key = ObjectIdentifier(live!)
        let pending: [ObjectIdentifier: Weak<HostedRowItem>] = [key: Weak(live!)]
        let menu = makeMenu(live!)
        var counts = [Int]()
        XCTAssertTrue(pending[key]?.value === live)
        let first = menu(320, .zero).start(next: { counts.append($0.count) })
        first.dispose()
        live = nil
        XCTAssertNil(pending[key]?.value)
        let second = menu(320, .zero).start(next: { counts.append($0.count) })
        second.dispose()
        XCTAssertEqual(counts, [1, 0])
    }
    func testGenericEqualityAndWeakReferenceLifetimes() {
        func agrees<T: AnyObject & Equatable>(_ lhs: T, _ rhs: T) -> Bool {
            lhs == rhs && lhs !== rhs
        }
        var first: HostedRowItem? = HostedRowItem(.zero, stableId: 12)
        weak var ref = first
        let read: () -> AnyHashable? = { [weak item = first] in item?.stableId }
        XCTAssertTrue(agrees(first!, HostedRowItem(.zero, stableId: 12)))
        XCTAssertEqual(read(), 12)
        first = nil
        XCTAssertNil(ref)
        XCTAssertNil(read())
    }
}
''')
body=read(base,'packages/HostedRows/Tests/HostedRowsTests/HostedRowsTests.swift')
cases=['testWidthFollowsTheOwnerThenTheLastMeasuredWidth','testOwnerAnswersViews','testRedrawAndHeightNotesReachTheOwnerOnlyForPlacedRows','testSettingTheOwnerNotifiesTheItem','testItemsCompareByStableId','testRowTextDropsItsTrailingChevron']
selected='import Foundation\nimport PlatformServices\nimport XCTest\n@testable import HostedRows\n'+trunc(body,'private final class RecordingOwner:', 'final class HostedRowsTests: XCTestCase')
write('Tests/RowTests/Hosted.swift',selected+'final class HostedRowsTests: XCTestCase {\n'+'\n'.join(method(body,'    func '+name+'(') for name in cases)+'''
    func testRedrawDropsAReleasedOwner() {
        let item = HostedRowItem(.zero, stableId: 5)
        item._index = 0
        var owner: RecordingOwner? = RecordingOwner()
        weak var ref = owner
        item.owner = owner
        item.redraw()
        XCTAssertEqual(owner?.reloads, [5])
        owner = nil
        XCTAssertNil(ref)
        XCTAssertNil(item.owner)
        item.redraw()
        item.noteHeightOfRow()
        XCTAssertNil(item.view)
    }
}
''')
names=sorted(n for p in (root/'Tests').rglob('*.swift') for n in re.findall(r'^    func (test\w+)\(',p.read_text(),re.M))
assert len(set(names))==len(names)==17
write('cases.txt','\n'.join(names)+'\n')
h=hashlib.sha256()
for p in sorted(x for x in root.rglob('*') if x.is_file()):
    h.update((p.relative_to(root).as_posix()+'\n').encode()+hashlib.sha256(p.read_bytes()).digest())
print('Expected tests',len(names))
print('Fixture digest',h.hexdigest())
