# input/

Coloque aqui o `game.ipa` **decifrado da sua cópia** se não quiser usar o
secret `IPA_URL` ou um release.

O workflow só lê `input/game.ipa`; o `.gitignore` ignora `*.ipa`, então
versionar exige `git add -f input/game.ipa` (repositório privado).

O SideStore assina o IPA, mas não decifra: um pacote da App Store com FairPlay
vai crashar depois de re-assinado.
