# Oxide Cheat — iOS (dylib / IPA)

Cheat para **Oxide: Survival Island Online** (Unity IL2CPP, iOS): ESP, aimbot e
freecam num menu flutuante. Projeto para a **sua** cópia do jogo.

> O `.ipa` final não é distribuído aqui: ele carrega o binário do jogo e a sua
> assinatura. O que está pronto é o dylib, o injetor e o fluxo de instalação.

## recursos

| recurso | como funciona |
|---|---|
| ESP | varre a classe de jogador, projeta cabeça/pé via `Camera.WorldToScreenPoint`, desenha em overlay UIKit |
| Aimbox | alvo = cabeça mais próxima do centro dentro do FOV; rotação via `Transform.set_rotation` |
| Freecam | desacopla a câmera, stick virtual para mover, arrastar para olhar |
| Dump | lista classes candidatas e membros da classe de jogador em `Documents/ocd_dump.txt` + NSLog |
| Hook | `LateUpdate` do controlador de câmera via Dobby (opcional; sem ele o polling ainda funciona) |

## estrutura

```
Makefile                  theos library target
src/config.h              nomes de classe/campo — preencher com o dump
src/il2cpp_api.*          resolução em runtime (dlsym, sem RVA)
src/unity_api.*           Camera/Transform/Quaternion/Object por nome
src/players.mm            registro + snapshot por frame
src/aimbot.mm             seleção de alvo + rotação
src/freecam.mm            câmera livre
src/hooks.mm              Dobby no LateUpdate da câmera
src/overlay.mm            ESP (drawRect) + input do freecam
src/menu.mm               menu, pass-through window, tick por frame
src/main.mm               constructor, espera o il2cpp, dispara o loop
tools/inject_ipa.py       LC_LOAD_DYLIB + bundle do dylib no IPA
vendor/README.md          build do Dobby
```

## 1. build do dylib

Precisa de macOS (ou WSL/Docker) com Theos e iOS SDK 16+.

```bash
export THEOS=~/theos
bash vendor/README.md   # na prática: siga os comandos de lá
bash scripts/build.sh
# -> dist/OxideCheat.dylib
```

Sem Dobby: remova `-DOCD_HAVE_DOBBY=1` e `-Lvendor/lib -ldobby` do `Makefile`.

## 2. build no GitHub Actions (sem Mac, sem jailbreak)

O workflow `.github/workflows/build-ipa.yml` roda em `ubuntu-latest` com o
toolchain Linux do Theos (o runner macOS padrão do GitHub está bloqueado por
plano, então Linux é o caminho).

1. Suba o projeto num repo do GitHub.
2. Tenha o `.ipa` **decifrado da sua cópia** (FairPlay não roda re-assinado;
   SideStore também não decifra).
3. Publique o IPA como asset de um release chamado **`ipa-assets`** (privado
   serve — o workflow baixa com o `GITHUB_TOKEN`), configure o secret
   `IPA_URL`, ou versionе `input/game.ipa` à força.
4. Actions → **build-ipa** → *Run workflow* (ou só `push` em `main`).
5. Baixe o artifact `OxideCheat-ipa` (contém `dist/OxideCheat.ipa`).

Sem IPA no passo 3, o workflow ainda entrega `OxideCheat-dylib` para injeção
manual.

## 3. instalar com SideStore

1. SideStore configurado no iPhone (pairing file + StosVPN ativos).
2. Baixe o artifact, descompacte e guarde `OxideCheat.ipa` no app Arquivos.
3. SideStore → **+** → escolha o `.ipa` → entre com o Apple ID → instale.
4. Abra Oxide; o botão `OX` sobe por cima do jogo.

Conta gratuita: 3 apps ativos, refresh a cada 7 dias.

**Alternativas**: Signum/ESign no próprio iPhone, ou Sideloadly no Windows com
a mesma IPA. TrollFools/TrollStore funciona se o aparelho suportar, sem
assinatura.

## 4. fechar o build com os nomes reais

O jogo não usa nomes fixos entre versões. O caminho:

1. Abra o jogo, toque em `OX` → **DUMP PLAYER CLASSES**.
2. Leia `Documents/ocd_dump.txt` (Filza/iTools) ou o log `[OCD]`.
3. Copie os nomes para `src/config.h`:
   - `OCD_PLAYER_CLASS` — ex.: `Player`, `PlayerController`
   - `OCD_FIELD_HEALTH` / `OCD_FIELD_MAX_HEALTH` — campos float
   - `OCD_CAMERA_CLASS` / `OCD_CAMERA_METHOD` — o `LateUpdate` do script de câmera
     (sem isso o freecam/aim ficam no modo polling)
4. Rebuild e reinstale.

Nada de offsets de código no projeto: classe, campo e método são resolvidos por
nome no processo vivo. Só o `FieldInfo` usa o fallback `0x18`.

## notas de engenharia

- **Servidor**: posição/vida são autoritativas no servidor em jogos online. O ESP
  reflete o que o cliente replica; o freecam é visual (não teleporta o corpo);
  o aimbot depende do cliente calcular o disparo. Se o servidor rejeitar, o teto
  é o que o cliente controla.
- **Crash-safety**: a lista de jogadores é re-escaneada a cada 1,5 s e cada
  instância tem o klass validado antes da leitura. Instância destruída no meio
  do frame ainda é um risco teórico — se crashar ao matar alguém, aumente a
  frequência do rescan em `players.mm`.
- **Detecção**: não há anti-cheat de kernel aqui; o vetor real é integridade do
  binário (assinatura) e telemetria do servidor. Mantenha o dylib fora de
  builds públicas e não reutilize o mesmo bundle assinado em massa.
- **iOS**: overlay é uma `UIWindow` pass-through; toques fora do menu e do
  freecam chegam ao jogo. Funciona em arm64/arm64e, iOS 14+.

## problemas comuns

| sintoma | causa provável |
|---|---|
| botão OX não aparece | dylib não carregou (assinatura/injeção) ou il2cpp não respondeu — veja `[OCD]` no log |
| ESP vazio | `OCD_PLAYER_CLASS` errado; rode o DUMP e ajuste |
| caixas no lugar errado | `OCD_HEAD_HEIGHT` ou resolução Unity/`UIScreen.scale` |
| freecam não gruda | `OCD_CAMERA_CLASS/METHOD` não resolvido; modo polling briga com o script de câmera |
| crash ao abrir | versão do Dobby ou hook em método com assinatura diferente — desligue `OCD_HAVE_DOBBY` e teste o polling |
