import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../domain/item/item.dart';
import '../../../domain/participant/participant.dart';
import '../../../infra/services/receipt_api_service.dart';
import '../../shared/controllers/split_screen_controller.dart';
import '../../shared/extentions/monetary_extention.dart';
import '../../shared/input_formatters/currency_text_input_formatter.dart';
import '../../shared/ui/extentions/monetary_extentions.dart';

class ImportReceiptScreen extends StatefulWidget {
  final SplitScreenController controller;

  const ImportReceiptScreen({super.key, required this.controller});

  @override
  State<ImportReceiptScreen> createState() => _ImportReceiptScreenState();
}

class _ImportReceiptScreenState extends State<ImportReceiptScreen> {
  final _picker = ImagePicker();
  final _apiService = ReceiptApiService();
  final _currencyFormatter = CurrencyTextInputFormatter();

  XFile? _image;
  List<_ReceiptItemDraft> _items = [];
  String? _errorMessage;
  bool _isProcessing = false;
  bool _isExitDialogOpen = false;
  bool _allowPop = false;

  @override
  void dispose() {
    _disposeDrafts();
    _apiService.dispose();
    super.dispose();
  }

  void _disposeDrafts() {
    for (final item in _items) {
      item.dispose();
    }
    _items = [];
  }

  Future<void> _selectImage(ImageSource source) async {
    try {
      final image = await _picker.pickImage(source: source);
      if (image == null || !mounted) return;

      setState(() {
        _disposeDrafts();
        _image = image;
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Não foi possível abrir a câmera ou a galeria.';
      });
    }
  }

  Future<void> _processImage() async {
    final image = _image;
    if (image == null || _isProcessing) return;

    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      final extractedItems = await _apiService.extractItems(image);
      if (!mounted) return;

      _disposeDrafts();
      setState(() {
        _items = extractedItems
            .map(
              (item) => _ReceiptItemDraft(
                item: item,
                participants: widget.controller.participants,
                currencyFormatter: _currencyFormatter,
              ),
            )
            .toList();
        if (_items.isEmpty) {
          _errorMessage = 'A API não encontrou itens nessa imagem.';
        }
      });
    } on ReceiptApiException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Não foi possível enviar a imagem. Verifique a conexão e tente novamente.';
      });
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  void _addItemsToCheck() {
    final parsedItems = _parseItemsForCheck();
    if (parsedItems == null) return;

    for (final item in parsedItems) {
      widget.controller.addItem(item: item);
    }
    _popScreen(imported: true);
  }

  List<Item>? _parseItemsForCheck() {
    final participants = widget.controller.participants;
    final parsedItems = <Item>[];

    for (final draft in _items) {
      final name = draft.nameController.text.trim();
      final price = draft.priceController.text.parseCurrency();
      final consumers = draft.selectedParticipants
          .where((index) => index >= 0 && index < participants.length)
          .map((index) => participants[index])
          .toList();

      if (name.length < 2 || price == null || price < 0 || consumers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Confira o nome, o valor e os participantes de cada item.',
            ),
          ),
        );
        return null;
      }

      parsedItems.add(
        Item(name: name, price: price, consumers: consumers),
      );
    }

    return parsedItems;
  }

  Future<void> _confirmExit() async {
    if (_isExitDialogOpen) return;
    _isExitDialogOpen = true;

    final shouldSaveItems = hasItens;
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          shouldSaveItems
              ? 'Salvar os itens antes de sair?'
              : 'Sair da importação?',
        ),
        content: Text(
          shouldSaveItems
              ? 'Se sair sem adicionar, a foto e os ${_items.length} itens extraídos serão perdidos.'
              : 'A foto selecionada será perdida se você sair agora.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'continue'),
            child: const Text('Continuar aqui'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'discard'),
            child: const Text('Descartar'),
          ),
          if (shouldSaveItems)
            FilledButton(
              onPressed: () => Navigator.pop(context, 'save'),
              child: const Text('Adicionar itens e sair'),
            ),
        ],
      ),
    );

    _isExitDialogOpen = false;
    if (!mounted) return;

    if (action == 'discard') {
      _popScreen(imported: false);
    } else if (action == 'save') {
      final parsedItems = _parseItemsForCheck();
      if (parsedItems == null) return;

      for (final item in parsedItems) {
        widget.controller.addItem(item: item);
      }
      _popScreen(imported: true);
    }
  }

  void _popScreen({required bool imported}) {
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).pop(imported);
      }
    });
  }

  double get _reviewTotal => _items.fold(
        0,
        (total, item) =>
            total + (item.priceController.text.parseCurrency() ?? 0),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: (!hasImageLoaded && !hasItens) || _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_allowPop) {
          _confirmExit();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Importar itens do cupom'),
          // leading: hasItens ? Icons ,
          backgroundColor: Colors.deepPurple,
          foregroundColor: Colors.white,
        ),
        body: Column(
          children: [
            Padding(
              // padding: const EdgeInsets.all(8.0),
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text(
                    'Escolha uma foto do cupom ou comanda.',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _imageSourceButton(
                          label: 'Câmera',
                          icon: Icons.camera_alt_outlined,
                          source: ImageSource.camera,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _imageSourceButton(
                          label: 'Galeria',
                          icon: Icons.photo_library_outlined,
                          source: ImageSource.gallery,
                        ),
                      ),
                    ],
                  ),
                  if (_image != null) ...[
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(
                        File(_image!.path),
                        height: _items.isEmpty ? 240 : 120,
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _isProcessing ? null : _processImage,
                      icon: const Icon(Icons.auto_awesome),
                      label:
                          Text(_isProcessing ? 'Lendo cupom...' : 'Ler cupom'),
                    ),
                  ],
                  if (_isProcessing) ...[
                    const SizedBox(height: 16),
                    const Center(child: CircularProgressIndicator()),
                  ],
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    _ErrorCard(message: _errorMessage!),
                  ],
                  if (_items.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text(
                      'Confira os itens e quem consumiu',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
            // CarouselView(
            //   itemExtent: itemExtent,
            //   children: children,
            // ),
            // TODO! refatorar usando CarouselView
            Expanded(
              child: ListView.separated(
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                scrollDirection: Axis.horizontal,
                itemCount: _items.length,
                itemBuilder: (context, index) => SizedBox(
                  width: MediaQuery.sizeOf(context).width - 40,
                  child: _buildItemCard(
                    context,
                    index,
                    _items[index],
                    widget.controller.participants,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Total: ${_reviewTotal.toCurrency()}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
        floatingActionButtonLocation:
            FloatingActionButtonLocation.miniStartFloat,
        floatingActionButton: Visibility(
          visible: hasItens,
          child: FilledButton.icon(
            onPressed: _addItemsToCheck,
            icon: const Icon(Icons.playlist_add),
            label: const Text('Adicionar itens'),
          ),
        ),
      ),
    );
  }

  bool get hasImageLoaded => _image != null;

  bool get hasItens => _items.isNotEmpty;

  Widget _imageSourceButton({
    required String label,
    required IconData icon,
    required ImageSource source,
  }) {
    return OutlinedButton.icon(
      onPressed: _isProcessing ? null : () => _selectImage(source),
      icon: Icon(icon),
      label: Text(label),
    );
  }

  Widget _buildItemCard(
    BuildContext context,
    int itemIndex,
    _ReceiptItemDraft draft,
    List<Participant> participants,
  ) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Item ${itemIndex + 1}',
                style: Theme.of(context).textTheme.titleSmall),
            TextField(
              controller: draft.nameController,
              decoration: const InputDecoration(labelText: 'Nome'),
            ),
            TextField(
              controller: draft.priceController,
              decoration: const InputDecoration(labelText: 'Valor'),
              keyboardType: TextInputType.number,
              inputFormatters: [_currencyFormatter],
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Text(
              'Quem consumiu?',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Wrap(
              spacing: 8,
              children: [
                for (var index = 0; index < participants.length; index++)
                  FilterChip(
                    label: Text(participants[index].name),
                    selected: draft.selectedParticipants.contains(index),
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          draft.selectedParticipants.add(index);
                        } else {
                          draft.selectedParticipants.remove(index);
                        }
                      });
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptItemDraft {
  final TextEditingController nameController;
  final TextEditingController priceController;
  final Set<int> selectedParticipants;

  _ReceiptItemDraft({
    required Item item,
    required List<Participant> participants,
    required CurrencyTextInputFormatter currencyFormatter,
  })  : nameController = TextEditingController(text: item.name),
        priceController = TextEditingController(
          text: currencyFormatter
              .formatEditUpdate(
                TextEditingValue.empty,
                TextEditingValue(
                  text: (item.price * 100).round().toString(),
                ),
              )
              .text,
        ),
        selectedParticipants =
            Set<int>.from(List.generate(participants.length, (index) => index));

  void dispose() {
    nameController.dispose();
    priceController.dispose();
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;

  const _ErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.red.shade50,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.red),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
