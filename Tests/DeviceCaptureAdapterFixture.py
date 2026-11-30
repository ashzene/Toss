"""Compile production scheduling methods with fake workers and recorded UI effects."""
from pathlib import Path
import re, sys
from textwrap import dedent, indent
source, scaffold, destination = map(Path, sys.argv[1:])
text = source.read_text()
names = ['deviceThatIsOn', 'lockedAlternate', 'selectCapture', 'selectionDeadline', 'retargetPipelineCapture', 'retargetCapture', 'admitCapture',
         'pumpCaptures', 'startPipelineCapture', 'fallBackFromBlackFrame', 'receivePipelineCapture', 'startQueuedPress',
         'retireFinishedDelivery', 'deliverCaptureResult',
         'startCapture', 'beginCapture', 'isCurrentActivation', 'locateAfterActivation', 'validateUninterruptedFocus']
methods = []
for name in names:
    found = list(re.finditer(r'^    private func ' + name + r'\(.*?^    \}', text, re.M | re.S))
    assert len(found) == 1, name
    methods.append(('    @discardableResult\n' if name == 'admitCapture' else '') + found[0].group().replace('private func', 'func', 1))
for name in ('singlePressDevice', 'doublePressDevice'):
    found = re.findall(r'^    private var ' + name + r': .+$', text, re.M)
    assert len(found) == 1, name
    methods.append(found[0].replace('private var', 'var', 1))
binding = re.findall(r'^    private struct PressBinding \{.*?^    \}', text, re.M | re.S)
assert len(binding) == 1
methods.append(binding[0].replace('private struct', 'struct', 1))
fixture = scaffold.read_text().replace('// PRODUCTION_METHODS', '\n'.join(methods))
# Execute the same final AX preflight as the real paste, with synthetic editor snapshots.
preflight = re.findall(r'^( +)try await self\.retryingSettlingTree\(tx\) \{\n(.*?)^\1\}', text, re.M | re.S)
assert len(preflight) == 1, 'paste preflight'
fixture = fixture.replace('                    // PRODUCTION_PASTE_PREFLIGHT', indent(dedent(preflight[0][1]).rstrip(), '                    '))

target = (source.parent / 'FocusedChatTarget.swift').read_text()
input_source = (source.parent / 'MacInput.swift').read_text()
observer = re.findall(r'^        deactivationObserver = NSWorkspace\.shared\.notificationCenter\.addObserver\(.*?^        \}', input_source, re.M | re.S)
assert len(observer) == 1, 'workspace deactivation observer'
fixture = fixture.replace('        // PRODUCTION_DEACTIVATION_OBSERVER', observer[0])
for contents, declaration, marker in [
    (target, 'func revalidateLease', 'PRODUCTION_DEFERRED_CHECK'),
    (target, 'func revalidateForPaste', 'PRODUCTION_REVALIDATION'),
    (target, 'func prepareSelectionForPaste', 'PRODUCTION_SELECTION_PREFLIGHT'),
    (input_source, 'func allowsPaste', 'PRODUCTION_INTERACTION_POLICY'),
    (input_source, 'nonisolated static func monitoredOwner', 'PRODUCTION_MONITORED_OWNER'),
    (input_source, 'nonisolated static func isVerticalScroll', 'PRODUCTION_VERTICAL_SCROLL'),
    (input_source, 'private static func ownerPID', 'PRODUCTION_EVENT_OWNER'),
    (input_source, 'private static func isTextEditingKey', 'PRODUCTION_KEY_POLICY'),
    (input_source, 'private static func kind', 'PRODUCTION_EVENT_KIND'),
    (input_source, 'private func record', 'PRODUCTION_EVENT_RECORD'),
]:
    found = re.findall(r'^    ' + declaration + r'\(.*?^    \}', contents, re.M | re.S)
    assert len(found) == 1, declaration
    fixture = fixture.replace('    // ' + marker, found[0])
for name in ('PhysicalTextKey', 'PasteInputPolicy'):
    found = re.findall(r'^(?:private )?enum ' + name + r' \{.*?^\}', input_source, re.M | re.S)
    assert len(found) == 1, name
    fixture = fixture.replace('// ' + name, found[0])
destination.write_text(fixture)
print('Compiled actual TossApp methods:', ', '.join(names))
