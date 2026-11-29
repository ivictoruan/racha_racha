import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:racha_racha/src/infra/services/receipt_api_service.dart';

void main() {
  late Directory tempDirectory;
  late File imageFile;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('racha_receipt_test');
    imageFile =
        File('${tempDirectory.path}${Platform.pathSeparator}receipt.jpg');
    await imageFile.writeAsBytes([1, 2, 3]);
  });

  tearDown(() async {
    await tempDirectory.delete(recursive: true);
  });

  test('sends multipart file to documented endpoint and parses items',
      () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(
        request.url.toString(),
        'https://racha-racha-api.vercel.app/converteImagemEmItens',
      );
      expect(
        request.headers['content-type'],
        startsWith('multipart/form-data'),
      );
      expect(request.body, contains('name="file"; filename="receipt.jpg"'));

      return http.Response(
        jsonEncode({
          'sucesso': true,
          'mensagem': '1 item extraído com sucesso.',
          'total_geral': 12.5,
          'itens': [
            {'nome': 'Suco', 'valor_total': 12.5},
          ],
        }),
        200,
      );
    });
    final service = ReceiptApiService(client: client);

    final items = await service.extractItems(XFile(imageFile.path));

    expect(items, hasLength(1));
    expect(items.single.name, 'Suco');
    expect(items.single.price, 12.5);
    expect(items.single.consumers, isEmpty);
    service.dispose();
  });

  test('surfaces API validation errors', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'sucesso': false,
          'mensagem': 'O arquivo enviado deve ser uma imagem válida.',
        }),
        400,
      ),
    );
    final service = ReceiptApiService(client: client);

    await expectLater(
      service.extractItems(XFile(imageFile.path)),
      throwsA(
        isA<ReceiptApiException>().having(
          (error) => error.message,
          'message',
          'O arquivo enviado deve ser uma imagem válida.',
        ),
      ),
    );
    service.dispose();
  });
}
