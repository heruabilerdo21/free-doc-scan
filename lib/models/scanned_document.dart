enum ScanFilterType {
  original('Asli'),
  magicColor('Magic Color'),
  shadowClean('Hapus Bayangan'),
  grayscale('Abu-abu'),
  bw('Hitam Putih'),
  brighten('Cerahkan');

  final String label;
  const ScanFilterType(this.label);

  static ScanFilterType fromName(String? name) {
    return ScanFilterType.values.firstWhere(
      (e) => e.name == name,
      orElse: () => ScanFilterType.original,
    );
  }
}

class ScannedPage {
  final String id;
  final String originalPath;
  final String processedPath;
  final ScanFilterType filter;
  final int rotationDegrees;
  final String? ocrText;

  const ScannedPage({
    required this.id,
    required this.originalPath,
    required this.processedPath,
    this.filter = ScanFilterType.magicColor,
    this.rotationDegrees = 0,
    this.ocrText,
  });

  ScannedPage copyWith({
    String? id,
    String? originalPath,
    String? processedPath,
    ScanFilterType? filter,
    int? rotationDegrees,
    String? ocrText,
  }) {
    return ScannedPage(
      id: id ?? this.id,
      originalPath: originalPath ?? this.originalPath,
      processedPath: processedPath ?? this.processedPath,
      filter: filter ?? this.filter,
      rotationDegrees: rotationDegrees ?? this.rotationDegrees,
      ocrText: ocrText ?? this.ocrText,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'originalPath': originalPath,
        'processedPath': processedPath,
        'filter': filter.name,
        'rotationDegrees': rotationDegrees,
        'ocrText': ocrText,
      };

  factory ScannedPage.fromJson(Map<String, dynamic> json) => ScannedPage(
        id: json['id'] as String,
        originalPath: json['originalPath'] as String,
        processedPath: json['processedPath'] as String,
        filter: ScanFilterType.fromName(json['filter'] as String?),
        rotationDegrees: (json['rotationDegrees'] as int?) ?? 0,
        ocrText: json['ocrText'] as String?,
      );
}

class ScannedDocument {
  final String id;
  final String title;
  final String folder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<ScannedPage> pages;
  final bool isStarred;

  const ScannedDocument({
    required this.id,
    required this.title,
    this.folder = 'Semua Dokumen',
    required this.createdAt,
    required this.updatedAt,
    required this.pages,
    this.isStarred = false,
  });

  ScannedDocument copyWith({
    String? id,
    String? title,
    String? folder,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<ScannedPage>? pages,
    bool? isStarred,
  }) {
    return ScannedDocument(
      id: id ?? this.id,
      title: title ?? this.title,
      folder: folder ?? this.folder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      pages: pages ?? this.pages,
      isStarred: isStarred ?? this.isStarred,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'folder': folder,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'pages': pages.map((p) => p.toJson()).toList(),
        'isStarred': isStarred,
      };

  factory ScannedDocument.fromJson(Map<String, dynamic> json) =>
      ScannedDocument(
        id: json['id'] as String,
        title: json['title'] as String,
        folder: (json['folder'] as String?) ?? 'Semua Dokumen',
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        pages: (json['pages'] as List<dynamic>)
            .map((p) => ScannedPage.fromJson(p as Map<String, dynamic>))
            .toList(),
        isStarred: (json['isStarred'] as bool?) ?? false,
      );
}
