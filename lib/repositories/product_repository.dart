import '../models/product.dart';
import '../services/product_api_service.dart';

// [CORREÇÃO — Problemas 2 e 4]
// Antes: não existia esta camada. A UI ia direto à API a cada operação,
// incluindo ao voltar da tela de detalhes.
// Agora: o repositório é o único ponto de decisão sobre a origem dos dados.
// Se o cache for válido (menos de 1 hora), retorna os dados locais sem nenhuma
// chamada de rede. Só busca na API quando o cache expirou ou ainda não existe.
//
// Padrão Singleton: uma única instância garante que o cache sobreviva entre
// navegações de tela durante toda a sessão do app.
class ProductRepository {
  ProductRepository._internal();
  static final ProductRepository _instance = ProductRepository._internal();
  factory ProductRepository() => _instance;

  final _api = ProductApiService();
  List<Product>? _cachedProducts;
  DateTime? _cacheTime;

  // TTL (Time To Live) de 1 hora — produtos não mudam com alta frequência,
  // então 1 hora é um equilíbrio razoável entre frescor e economia de rede.
  static const _ttl = Duration(hours: 1);

  bool get _isCacheValid =>
      _cachedProducts != null &&
      _cacheTime != null &&
      DateTime.now().difference(_cacheTime!) < _ttl;

  // Retorna imediatamente se o cache for válido; caso contrário busca na rede,
  // armazena o resultado e registra o instante da atualização.
  Future<List<Product>> getProducts() async {
    if (_isCacheValid) {
      return _cachedProducts!;
    }

    final products = await _api.fetchProducts();
    _cachedProducts = products;
    _cacheTime = DateTime.now();
    return products;
  }
}
