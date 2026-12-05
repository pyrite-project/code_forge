import 'package:code_forge/LSP/lsp.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Auto-import items carry a display-only " (import module)" hint. Servers
  // either merge it into `label` (ty, when the client lacks label-details
  // support) or send it via `labelDetails`; the buffer must only ever receive
  // the plain name, never the hint.
  group('LspCompletion.insertionText', () {
    LspCompletion item(Map<String, dynamic> raw) => LspCompletion(
      label: raw['label'] as String? ?? '',
      itemType: CompletionItemType.function,
      completionItem: raw,
    );

    test('prefers a plain insertText over the decorated label', () {
      final completion = item({
        'label': 'pread (import uos)',
        'insertText': 'pread',
        'insertTextFormat': 1,
      });
      expect(completion.insertionText, 'pread');
    });

    test('falls back to a plain textEdit.newText', () {
      const wordRange = {
        'start': {'line': 0, 'character': 0},
        'end': {'line': 0, 'character': 3},
      };
      final completion = item({
        'label': 'ArithmeticError',
        'textEdit': {'newText': 'ArithmeticError', 'range': wordRange},
      });
      expect(completion.insertionText, 'ArithmeticError');
    });

    test('strips the auto-import suffix from the label as a last resort', () {
      expect(
        item({'label': 'pread (import uos)'}).insertionText,
        'pread',
      );
      expect(
        item({'label': 'import_module (import importlib)'}).insertionText,
        'import_module',
      );
    });

    test('keeps a label that merely mentions import mid-name', () {
      // Only a trailing suffix is decoration; an identifier that contains
      // "import" without the parenthesised tail stays untouched.
      expect(item({'label': 'importlib'}).insertionText, 'importlib');
    });

    test('does not insert raw snippet bodies', () {
      final completion = item({
        'label': 'main',
        'insertText': r'main(${1:args})',
        'insertTextFormat': 2,
      });
      expect(completion.insertionText, 'main');
    });

    test('clean label wins when labelDetails carry the hint', () {
      // What ty sends once the client advertises labelDetailsSupport: the
      // hint moves to labelDetails, which getCompletions parses into
      // labelDetail.
      final completion = LspCompletion(
        label: 'probe',
        itemType: CompletionItemType.function,
        labelDetail: ' (import probe)',
        completionItem: {
          'label': 'probe',
          'insertText': 'probe',
          'labelDetails': {'detail': ' (import probe)'},
        },
      );
      expect(completion.insertionText, 'probe');
      expect(completion.displayDetail, '(import probe)');
    });

    test('displayDetail prefers the importUri convention', () {
      final completion = LspCompletion(
        label: 'probe',
        itemType: CompletionItemType.function,
        importUri: ['uos'],
        labelDetail: ' (import uos)',
        completionItem: const {'label': 'probe'},
      );
      expect(completion.displayDetail, 'uos');
    });

    test('additionalTextEdits parses the auto-import statement', () {
      // The exact shape ty ships with an auto-import completion response.
      final completion = item({
        'label': 'probe (import probe)',
        'insertText': 'probe',
        'additionalTextEdits': [
          {
            'newText': 'import probe\n',
            'range': {
              'start': {'line': 0, 'character': 0},
              'end': {'line': 0, 'character': 0},
            },
          },
        ],
      });
      expect(completion.additionalTextEdits, hasLength(1));
      expect(completion.additionalTextEdits[0]['newText'], 'import probe\n');
    });

    test('additionalTextEdits is empty when the server sends none', () {
      expect(item({'label': 'plain'}).additionalTextEdits, isEmpty);
      expect(item({'label': 'plain', 'additionalTextEdits': null})
          .additionalTextEdits, isEmpty);
    });
  });
}
