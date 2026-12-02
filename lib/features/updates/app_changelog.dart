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
      version: '0.4.4',
      releaseTitle: 'Agora também no iPhone (iOS)',
      features: [
        'Versão pra iPhone (.ipa) gerada automaticamente nas Releases junto com o APK do Android.',
        'Notificações de chegada e alarme vibratório configurados nativamente pro iOS.',
      ],
      fixes: [
        'Permissões de GPS em primeiro e segundo plano ajustadas pro iPhone.',
        'Verificador de atualização agora puxa automaticamente o arquivo certo pra cada sistema (.apk ou .ipa).',
      ],
    ),
    VersionChangelog(
      version: '0.4.3',
      releaseTitle: 'Mapa vetorizado, atualização direto no app e espera estilo Uber',
      features: [
        'Mapa agora é vetorizado: pode dar zoom à vontade que as ruas e nomes continuam nítidos, sem ficar borrado.',
        'Atualização agora baixa e instala direto dentro do NoPonto, sem te jogar pro site do GitHub.',
        'Na espera pela parada, agora aparece só o ônibus mais próximo vindo com a linha azul do trajeto até você (igual ao Uber).',
        'Visual mais limpo: todos os emojis foram trocados por ícones.',
      ],
      fixes: [
        'Atualização do GPS dos ônibus bem mais rápida (a cada 4s em vez de esperar 30s) e movimento liso pela rua.',
        'Tiramos aquelas bolinhas de quantidade de paradas que ficavam poluindo o mapa no modo de navegação.',
        'Alarme vibratório de descida e chegada agora vibra forte de verdade e pede permissão de notificação certinho no Android.',
        'Assinatura do APK ajustada pra parar de dar erro na hora de instalar uma versão nova por cima da antiga.',
      ],
    ),
    VersionChangelog(
      version: '0.4.2',
      releaseTitle: 'Ônibus deslizando pela rua sem travar',
      features: [
        'Ônibus reais agora continuam andando liso pela rua entre um sinal de GPS e outro.',
      ],
      fixes: [
        'Ônibus parado no terminal não fica andando sozinho no mapa.',
      ],
    ),
    VersionChangelog(
      version: '0.4.1',
      releaseTitle: 'Rotas melhores e sua localização ao vivo',
      features: [
        'Seu ponto azul agora se mexe em tempo real no mapa conforme você anda.',
        'Aviso na parada quando o ônibus tá chegando e botão pra confirmar o embarque.',
        'Rotas bem mais rápidas e sem desvios malucos, misturando ônibus ao vivo com a tabela.',
      ],
      fixes: [
        'Distância a pé atualiza ao vivo enquanto você vai até a parada.',
      ],
    ),
    VersionChangelog(
      version: '0.4.0',
      releaseTitle: 'Atualizações, configurações e buscas recentes',
      features: [
        'Aviso de nova versão direto no app e tela de configurações com a versão instalada.',
        'Buscas recentes salvas no celular, botão "Como chegar" nas paradas e inversão rápida de origem e destino.',
      ],
      fixes: [
        'Tema escolhido (escuro, claro ou sistema) e distância do alarme agora ficam salvos.',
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
