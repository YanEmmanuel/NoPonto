class VersionChangelog {
  const VersionChangelog({
    required this.version,
    required this.releaseTitle,
    required this.features,
    required this.fixes,
  });

  final String version;
  final String releaseTitle;
  final List<String> features;
  final List<String> fixes;
}

class AppChangelog {
  const AppChangelog._();

  static const List<VersionChangelog> history = [
    VersionChangelog(
      version: '0.4.2',
      releaseTitle: 'Ônibus reais andando continuamente pela rua em 60fps',
      features: [
        'Movimento contínuo em tempo real para ônibus oficiais e colaborativos: os veículos agora deslizam continuamente pelas ruas entre cada atualização do GPS, sem parar e travar.',
        'Reconciliação elástica inteligente: acelera suavemente quando chega novo sinal à frente, desacelera naturalmente ao aproximar de paradas e nunca volta para trás.',
      ],
      fixes: [
        'Ônibus parados no terminal ou sem sinal recente permanecem corretamente estacionados sem deslizar indevidamente.',
      ],
    ),
    VersionChangelog(
      version: '0.4.1',
      releaseTitle: 'Rotas muito mais rápidas, GPS ao vivo e embarque estilo Uber',
      features: [
        'Acompanhamento estilo Uber na parada: veja o ônibus chegando em tempo real com barra de progresso, distância e botão para ver o veículo no mapa.',
        'Alertas automáticos quando o ônibus está se aproximando da parada ("Prepare-se") e quando chega ("Você já embarcou? Começar embarque").',
        'Sua localização (ponto azul no mapa) agora acompanha seu deslocamento em tempo real com indicador de direção.',
        'Motor de rotas reconstruído: cálculo muito mais rápido, cruzando ônibus reais próximos com previsões oficiais e opção a pé para trajetos curtos.',
      ],
      fixes: [
        'Eliminados desvios longos e caminhadas desnecessárias na escolha da melhor parada e linha.',
        'Atualização em tempo real da distância restante enquanto você caminha até a parada.',
      ],
    ),
    VersionChangelog(
      version: '0.4.0',
      releaseTitle: 'Atualizações automáticas e mais praticidade no dia a dia',
      features: [
        'Verificação automática de novas versões pelo GitHub com botão direto para baixar o APK atualizado.',
        'Modal de novidades após atualizar para você acompanhar novas funções e correções.',
        'Novo menu de Configurações e Sobre mostrando a versão atual do app e sincronização manual dos dados offline.',
        'Buscas recentes salvas localmente para acessar suas linhas e paradas em 1 toque.',
        'Botão "Como chegar" direto em qualquer parada e inversão rápida de origem e destino no planejador.',
        'Favoritos integrados no "Para onde vamos?" e destaque automático para a próxima saída programada da linha.',
        'Tema (Escuro, Claro ou Sistema) e antecedência do Alarme de Desembarque (1, 2 ou 3 paradas) salvos no aparelho.',
      ],
      fixes: [
        'Atualização manual de horários e paradas diretamente no painel principal.',
        'Toque em qualquer parada da linha do tempo para centralizar no mapa instantaneamente.',
        'Melhorias gerais de estabilidade e limpeza interna do aplicativo.',
      ],
    ),
    VersionChangelog(
      version: '0.3.5',
      releaseTitle: 'Estabilidade e modo offline aprimorado',
      features: [
        'Base de paradas e linhas embutida para funcionamento imediato mesmo sem internet.',
      ],
      fixes: [
        'Correções de inicialização no Android, estabilidade do SQLite e ajuste de conexão com a API oficial.',
      ],
    ),
  ];

  static VersionChangelog forVersion(String version) {
    final normalized = normalizeVersion(version);
    for (final entry in history) {
      if (normalizeVersion(entry.version) == normalized) {
        return entry;
      }
    }
    return history.first;
  }

  static String normalizeVersion(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    final plusIndex = cleaned.indexOf('+');
    if (plusIndex != -1) {
      cleaned = cleaned.substring(0, plusIndex);
    }
    final dashIndex = cleaned.indexOf('-');
    if (dashIndex != -1) {
      cleaned = cleaned.substring(0, dashIndex);
    }
    return cleaned.trim();
  }
}
