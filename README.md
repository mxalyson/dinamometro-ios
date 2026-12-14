# Dinamômetro (iOS)

App de iPhone para usar a balança de gancho WeiHeng WH-C06 (Bluetooth, "IF_B7W") como dinamômetro.

- Lê o peso dos anúncios Bluetooth da balança (sem pareamento).
- Força ao vivo (kgf, N, N/kg), tara, pico, gráfico.
- Grava tentativas por paciente/teste/lado, calcula déficit D/E e exporta CSV.

## Gerar o app
Cada push na `main` roda o GitHub Actions ("Gerar app (IPA)") e gera o arquivo `Dinamometro.ipa` em Artifacts.

## Instalar no iPhone (Windows)
1. Baixe o `Dinamometro-ipa` em Actions > última execução > Artifacts e descompacte.
2. Instale o Sideloadly (sideloadly.io) e o iTunes/Apple Devices.
3. Conecte o iPhone no cabo, arraste o `.ipa` no Sideloadly, coloque seu Apple ID e clique Start.
4. No iPhone: Ajustes > Geral > VPN e Gerenciamento de Dispositivos > confiar no seu Apple ID.
5. Ative o Modo de Desenvolvedor (Ajustes > Privacidade e Segurança) se o iPhone pedir.
6. A cada 7 dias, repita o passo 3 para renovar.
