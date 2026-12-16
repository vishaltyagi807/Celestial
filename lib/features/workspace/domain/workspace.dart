import 'package:celestial/features/workspace/domain/api_request.dart';
import 'package:celestial/features/workspace/domain/environment.dart';

sealed class WorkspaceNode {
  const WorkspaceNode({required this.name, required this.path});

  final String name;
  final String path;
}

class FolderNode extends WorkspaceNode {
  const FolderNode({
    required super.name,
    required super.path,
    this.children = const [],
  });

  final List<WorkspaceNode> children;
}

class RequestNode extends WorkspaceNode {
  const RequestNode({
    required super.name,
    required super.path,
    required this.method,
  });

  final HttpMethod method;
}

class Workspace {
  const Workspace({
    required this.root,
    required this.name,
    required this.tree,
    required this.environments,
  });

  final String root;
  final String name;
  final List<WorkspaceNode> tree;
  final List<Environment> environments;

  int get requestCount => _count(tree);

  static int _count(List<WorkspaceNode> nodes) => nodes.fold(
    0,
    (sum, node) => switch (node) {
      FolderNode() => sum + _count(node.children),
      RequestNode() => sum + 1,
    },
  );

  Workspace copyWith({
    List<WorkspaceNode>? tree,
    List<Environment>? environments,
  }) {
    return Workspace(
      root: root,
      name: name,
      tree: tree ?? this.tree,
      environments: environments ?? this.environments,
    );
  }
}
