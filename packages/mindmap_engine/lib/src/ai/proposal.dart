import 'dart:convert';

import '../edit/branch.dart';
import '../edit/commands.dart';
import '../edit/diff.dart';
import '../edit/edit.dart';
import '../model/mind_map.dart';
import '../model/validation.dart';

/// An assistant's proposed change of a map, as structured data.
///
/// The engine never calls a model. A host builds the request (with
/// [mindMapContextOutline] and [mindMapProposalInstructions]) through its
/// own AI platform and privacy rules, parses the answer here, shows the
/// [ProposalPreview], and only after the person approves applies the edit
/// through its own command path. A proposal that does not parse, names
/// nodes that do not exist, or exceeds the limits is refused whole.
final class MindMapProposal {
  MindMapProposal({required this.summary, required List<ProposedOperation> operations})
      : operations = List.unmodifiable(operations);
  final String summary;
  final List<ProposedOperation> operations;

  static const maxOperations = 200;
  static const maxNewNodes = 1000;

  /// Reads the JSON a model answered (a code fence around it is allowed).
  /// Throws [ProposalException] when it is not a valid proposal.
  factory MindMapProposal.parse(String answer) {
    var text = answer.trim();
    final fence = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$').firstMatch(text);
    if (fence != null) text = fence[1]!;
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const ProposalException('the answer is not JSON');
    }
    if (json is! Map<String, Object?>) throw const ProposalException('the answer is not a JSON object');
    final ops = json['operations'];
    if (ops is! List) throw const ProposalException('the answer has no list of operations');
    if (ops.length > maxOperations) throw const ProposalException('the answer has too many operations');
    final summary = json['summary'];
    var newNodes = 0;
    final out = <ProposedOperation>[];
    for (final o in ops) {
      if (o is! Map<String, Object?>) throw const ProposalException('an operation is not an object');
      final op = ProposedOperation._fromJson(o);
      if (op is AddBranchOperation) newNodes += op.branch.size;
      out.add(op);
    }
    if (newNodes > maxNewNodes) throw const ProposalException('the answer adds too many nodes');
    return MindMapProposal(summary: summary is String ? summary : '', operations: out);
  }

  /// The single edit that does every operation, in order, on [map]; a
  /// failing operation refuses the whole proposal. Keys (`$name`) of new
  /// nodes can be used by later operations of the same proposal.
  ProposalPreview preview(MindMap map, MindMapCommands commands) {
    var working = map;
    final keys = <String, String>{};
    String resolve(String ref) {
      if (ref.startsWith(r'$')) {
        return keys[ref.substring(1)] ?? (throw ProposalException('no new node is named $ref'));
      }
      if (!working.contains(ref)) throw ProposalException('there is no node $ref');
      return ref;
    }

    final focus = <String>[];
    for (final op in operations) {
      final Edit e;
      try {
        switch (op) {
          case AddBranchOperation(:final parentRef, :final branch, :final index):
            final parent = resolve(parentRef);
            e = commands.insertBranch(working, parent, branch, index: index, label: 'ai.addBranch');
            // Name the new nodes by their keys, in the order they were made.
            final added = [for (final c in e.changes) if (c is NodeChange && c.before == null) c.after!];
            void name(BranchSpec s, String id) {
              if (s.key != null) keys[s.key!] = id;
              final kids = [for (final n in added) if (n.parentId == id) n]..sort((a, b) => a.orderKey.compareTo(b.orderKey));
              for (var i = 0; i < s.children.length && i < kids.length; i++) {
                name(s.children[i], kids[i].id);
              }
            }

            name(branch, e.focus.first);
            focus.addAll(e.focus);
          case RenameOperation(:final nodeRef, :final text):
            e = commands.setText(working, resolve(nodeRef), text);
          case SetNotesOperation(:final nodeRef, :final notes):
            e = commands.setNotes(working, resolve(nodeRef), notes);
          case MoveOperation(:final nodeRef, :final parentRef, :final index):
            e = commands.move(working, [resolve(nodeRef)], parentId: resolve(parentRef), index: index);
          case AddRelationshipOperation(:final sourceRef, :final targetRef, :final type, :final label):
            e = commands.addRelationship(working, resolve(sourceRef), resolve(targetRef), type: type, label: label);
          case AddTagOperation(:final nodeRef, :final tag):
            e = commands.addTag(working, [resolve(nodeRef)], tag);
          case DeleteOperation(:final nodeRef):
            e = commands.delete(working, [resolve(nodeRef)]);
        }
        working = applyEdit(working, e, limits: commands.limits);
      } on EditRejected catch (x) {
        throw ProposalException('an operation cannot be done: ${x.message}');
      } on InvalidMindMapException catch (x) {
        throw ProposalException('an operation breaks a rule: ${x.issues.first.message}');
      }
    }
    final edit = diffMaps(map, working, label: 'ai.proposal');
    final withFocus = Edit(label: edit.label, changes: edit.changes, focus: focus, focusOnUndo: const []);
    return ProposalPreview(withFocus, EditSummary.of(withFocus), working);
  }
}

/// What approving a proposal would do.
final class ProposalPreview {
  const ProposalPreview(this.edit, this.summary, this.result);
  final Edit edit;
  final EditSummary summary;

  /// The map as it would be (for showing it before approval).
  final MindMap result;
}

final class ProposalException implements Exception {
  const ProposalException(this.message);
  final String message;
  @override
  String toString() => 'ProposalException: $message';
}

sealed class ProposedOperation {
  const ProposedOperation();

  static String _s(Map<String, Object?> j, String k) {
    final v = j[k];
    if (v is! String || v.isEmpty) throw ProposalException('"$k" is missing in an operation');
    return v;
  }

  static int? _i(Map<String, Object?> j, String k) {
    final v = j[k];
    if (v == null) return null;
    if (v is! int || v < 0) throw ProposalException('"$k" must be a whole number');
    return v;
  }

  static BranchSpec _branch(Object? j, int depth) {
    if (depth > 32) throw const ProposalException('a proposed branch is too deep');
    if (j is! Map<String, Object?>) throw const ProposalException('a branch must be an object');
    final text = j['text'], notes = j['notes'] ?? '', key = j['key'], kids = j['children'] ?? const <Object?>[];
    if (text is! String || notes is! String || (key != null && key is! String) || kids is! List) {
      throw const ProposalException('a branch needs a text');
    }
    return BranchSpec(
      text: text,
      notes: notes,
      key: key as String?,
      children: [for (final c in kids) _branch(c, depth + 1)],
    );
  }

  factory ProposedOperation._fromJson(Map<String, Object?> j) => switch (j['op']) {
        'addBranch' => AddBranchOperation(_s(j, 'parent'), _branch(j['branch'], 0), index: _i(j, 'index')),
        'rename' => RenameOperation(_s(j, 'node'), j['text'] is String ? j['text'] as String : throw const ProposalException('"text" is missing')),
        'setNotes' => SetNotesOperation(_s(j, 'node'), j['notes'] is String ? j['notes'] as String : throw const ProposalException('"notes" is missing')),
        'move' => MoveOperation(_s(j, 'node'), _s(j, 'parent'), index: _i(j, 'index')),
        'addRelationship' => AddRelationshipOperation(_s(j, 'source'), _s(j, 'target'),
            type: j['type'] is String ? j['type'] as String : 'related', label: j['label'] is String ? j['label'] as String : ''),
        'addTag' => AddTagOperation(_s(j, 'node'), _s(j, 'tag')),
        'delete' => DeleteOperation(_s(j, 'node')),
        _ => throw ProposalException('unknown operation "${j['op']}"'),
      };
}

final class AddBranchOperation extends ProposedOperation {
  const AddBranchOperation(this.parentRef, this.branch, {this.index});
  final String parentRef;
  final BranchSpec branch;
  final int? index;
}

final class RenameOperation extends ProposedOperation {
  const RenameOperation(this.nodeRef, this.text);
  final String nodeRef;
  final String text;
}

final class SetNotesOperation extends ProposedOperation {
  const SetNotesOperation(this.nodeRef, this.notes);
  final String nodeRef;
  final String notes;
}

final class MoveOperation extends ProposedOperation {
  const MoveOperation(this.nodeRef, this.parentRef, {this.index});
  final String nodeRef;
  final String parentRef;
  final int? index;
}

final class AddRelationshipOperation extends ProposedOperation {
  const AddRelationshipOperation(this.sourceRef, this.targetRef, {this.type = 'related', this.label = ''});
  final String sourceRef;
  final String targetRef;
  final String type;
  final String label;
}

final class AddTagOperation extends ProposedOperation {
  const AddTagOperation(this.nodeRef, this.tag);
  final String nodeRef;
  final String tag;
}

final class DeleteOperation extends ProposedOperation {
  const DeleteOperation(this.nodeRef);
  final String nodeRef;
}

/// The branch at [fromId] (default: the whole map) as indented lines
/// `[id] text`, for a model to read as data. Stops at [maxChars] and says
/// so on the last line.
String mindMapContextOutline(MindMap map, {String? fromId, int maxChars = 20000, bool withNotes = false}) {
  final out = StringBuffer();
  final start = fromId ?? map.rootId;
  final base = map.depthOf(start) ?? 0;
  for (final n in map.preorder(start)) {
    final line = '${'  ' * ((map.depthOf(n.id) ?? 0) - base)}[${n.id}] ${n.text.replaceAll('\n', ' ')}'
        '${withNotes && n.notes.isNotEmpty ? ' (notes: ${n.notes.replaceAll('\n', ' ')})' : ''}';
    if (out.length + line.length + 1 > maxChars) {
      out.writeln('… (the rest of the map is left out)');
      break;
    }
    out.writeln(line);
  }
  return out.toString();
}

/// What an assistant is told about the answer format. Hosts add their own
/// task ("expand the node [x]", "suggest links") and safety instructions.
const mindMapProposalInstructions = '''
Answer with one JSON object and nothing else:
{"summary": "<one sentence>", "operations": [ ... ]}
Each operation is one of:
{"op":"addBranch","parent":"<node id or \$key>","index":<optional position>,"branch":{"text":"...","notes":"<optional>","key":"<optional name>","children":[<branches>]}}
{"op":"rename","node":"<id or \$key>","text":"..."}
{"op":"setNotes","node":"<id or \$key>","notes":"..."}
{"op":"move","node":"<id or \$key>","parent":"<id or \$key>","index":<optional>}
{"op":"addRelationship","source":"<id or \$key>","target":"<id or \$key>","type":"related","label":"<optional>"}
{"op":"addTag","node":"<id or \$key>","tag":"..."}
{"op":"delete","node":"<id>"}
Node ids are the ones in square brackets in the map outline. A new branch node with "key":"k" can be named "\$k" by later operations. Use only ids that are in the outline.''';
