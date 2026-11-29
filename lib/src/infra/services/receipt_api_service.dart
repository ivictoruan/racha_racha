import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../domain/item/item.dart';

class ReceiptApiException implements Exception {
  final String message;

  const ReceiptApiException(this.message);

  @override
  String toString() => message;
}

class ReceiptApiService {
  static const _baseUrl = 'https://racha-racha-api.vercel.app';
  static const _timeout = Duration(seconds: 120);

  final http.Client _client;

  ReceiptApiService({http.Client? client}) : _client = client ?? http.Client();

  Future<List<Item>> extractItems(XFile image) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$_baseUrl/converteImagemEmItens'),
    );
    request.files.add(
      await http.MultipartFile.fromPath(
        'file',
        image.path,
        filename: image.name,
      ),
    );

    final streamedResponse = await _client.send(request).timeout(_timeout);
    final response =
        await http.Response.fromStream(streamedResponse).timeout(_timeout);
    final Object? decodedBody;

    try {
      decodedBody = jsonDecode(response.body);
    } on FormatException {
      throw const ReceiptApiException(
        'A API retornou uma resposta que não pôde ser lida.',
      );
    }

    if (decodedBody is! Map<String, dynamic>) {
      throw const ReceiptApiException(
          'A resposta da API está fora do formato esperado.');
    }

    final message = decodedBody['mensagem'] is String
        ? decodedBody['mensagem'] as String
        : null;

    if (response.statusCode != 200) {
      throw ReceiptApiException(
        message ?? 'A API retornou o erro ${response.statusCode}.',
      );
    }

    if (decodedBody['sucesso'] != true) {
      throw ReceiptApiException(
        message ?? 'Não foi possível extrair os itens dessa imagem.',
      );
    }

    final rawItems = decodedBody['itens'];
    if (rawItems is! List) {
      throw const ReceiptApiException(
        'A resposta da API não contém uma lista de itens válida.',
      );
    }

    return rawItems.map((rawItem) {
      if (rawItem is! Map<String, dynamic> ||
          rawItem['nome'] is! String ||
          rawItem['valor_total'] is! num) {
        throw const ReceiptApiException(
          'A API retornou um item em formato inválido.',
        );
      }

      return Item(
        name: rawItem['nome'] as String,
        price: (rawItem['valor_total'] as num).toDouble(),
        consumers: const [],
      );
    }).toList();
  }

  void dispose() {
    _client.close();
  }
}
