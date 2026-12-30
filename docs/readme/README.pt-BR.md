<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="banner-dark.png">
    <img src="banner-light.png" alt="page-larder" width="1280">
  </picture>
</p>

<p align="center"><strong>Uma biblioteca para ler depois, no seu próprio servidor. Ela abre na frase em que você parou.</strong></p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.es.md">Español</a> · <a href="README.ja.md">日本語</a> · <b>Português (Brasil)</b></p>

<p align="center"><a href="https://eastrouter.com/?utm_source=github&amp;utm_campaign=oss-page-larder">Site</a> · <a href="#instalação">Instalação</a> · <a href="../../GUIDE.md">Guia</a></p>

<p align="center"><sub>O programa e o guia estão em inglês.</sub></p>

## O que faz

- **Guarda onde você parou.** Dar uma olhada ou pular para outra parte mantém o ponto onde você parou, até você continuar lendo dali ou escolher `Read on from here`.
- **Guarda o texto.** Cole um endereço e o texto legível fica armazenado no seu servidor. Se não for possível buscar uma página, cole o texto dela.
- **Acha uma palavra.** Pesquise no texto completo de tudo o que você salvou, inclusive no arquivo. As frases com suas palavras aparecem, e cada uma leva ao seu ponto.
- **Marca trechos.** Destaque frases e adicione uma observação. Todos os destaques ficam listados em um só lugar, cada um com o caminho de volta ao texto.
- **Fica em ordem.** Tags, favoritos, lidos e um arquivo que a busca continua alcançando.
- **Leitura do seu jeito.** Três tamanhos de texto, três larguras, modo claro e escuro, no computador e no navegador do celular.
- **Deixa você sair.** Todas as suas páginas e destaques são exportados em um único arquivo Markdown.

## Veja funcionando

### 1. Salve um artigo pelo endereço

Clique em `Save a page`, cole o endereço e clique em `Save`. Seu servidor guarda o texto legível, sem menus nem publicidade.

<p align="center"><img src="step-1.png" alt="A biblioteca do page-larder enquanto o servidor busca uma página que está sendo salva" width="860"></p>

### 2. Continue na sua frase

A biblioteca mostra em letras grandes a frase em que você parou. Clique nela e você volta para o meio do texto.

<p align="center"><img src="step-2.png" alt="A biblioteca do page-larder: a frase em que você parou em letras grandes, com um cursor azul antes dela, e a lista de páginas salvas abaixo" width="860"></p>

### 3. Marque o que quiser guardar

Clique em `Mark passages` e depois em uma frase. Se quiser, adicione uma observação e salve o destaque.

<p align="center"><img src="step-3.png" alt="A tela de leitura com uma frase escolhida, a mesma frase exibida como o trecho a ser marcado, um campo para observação e a opção de salvar ou cancelar" width="860"></p>

### 4. Reencontre depois

`Search` procura nos títulos e nos textos. Clique em uma frase encontrada e a página se abre naquele ponto.

<p align="center"><img src="step-4.png" alt="Resultados da busca: o número de páginas encontradas e cada página com as frases correspondentes, com as palavras encontradas marcadas" width="860"></p>

## Instalação

Você precisa do [Docker](https://docs.docker.com/get-started/get-docker/).

```sh
git clone https://github.com/eastrouter-ai/page-larder && cd page-larder && docker compose up
```

Na primeira vez, o aplicativo é compilado, o que pode levar alguns minutos. Depois, abra `http://localhost:4000`.

## O que não faz

Não há aplicativos para celular nem extensão de navegador. Ele não guarda imagens, não lê em voz alta, não compartilha páginas nem usa IA.

Ele não consegue buscar páginas que exigem login. Páginas que precisam de JavaScript trazem pouco ou nenhum texto.

## Guia

Configurações, seus dados, desenvolvimento e muito mais estão no [guia](../../GUIDE.md) (em inglês).

---

Uma versão de código aberto do Acme Reader, sem vínculo com Acme Inc.

Feito por [EastRouter](https://eastrouter.com/?utm_source=github&utm_campaign=oss-page-larder)

Publicado no estado em que se encontra por um processo automático e sem manutenção.

Licença: [MIT](../../LICENSE)
