<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="banner-dark.png">
    <img src="banner-light.png" alt="page-larder" width="1280">
  </picture>
</p>

<p align="center"><strong>Una biblioteca para leer más tarde en tu propio servidor. Se abre en la frase donde te quedaste.</strong></p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · <b>Español</b> · <a href="README.ja.md">日本語</a> · <a href="README.pt-BR.md">Português (Brasil)</a></p>

<p align="center"><a href="https://eastrouter.com/?utm_source=github&amp;utm_campaign=oss-page-larder">Sitio web</a> · <a href="#instalación">Instalación</a> · <a href="../../GUIDE.md">Guía</a></p>

<p align="center"><sub>El programa y su guía están en inglés.</sub></p>

## Qué hace

- **Recuerda por dónde vas.** Si echas un vistazo o saltas a otra parte, tu lugar se conserva hasta que sigas leyendo desde ahí o elijas `Read on from here`.
- **Conserva el texto.** Pega una dirección y el texto legible se guarda en tu servidor. Si no se puede obtener una página, pega su texto.
- **Encuentra palabras.** Busca en el texto completo de todo lo que guardaste, también en el archivo. Se muestran las frases con tus palabras, y cada una lleva a su lugar.
- **Marca pasajes.** Resalta frases y añade un comentario. Todos los resaltados aparecen en un solo lugar, cada uno con el camino de vuelta al texto.
- **Todo en orden.** Etiquetas, favoritos, leídos y un archivo al que la búsqueda también llega.
- **Se lee como te gusta.** Tres tamaños de texto, tres anchos, claro y oscuro, en un equipo y en el navegador de un teléfono.
- **Te deja marchar.** Todas tus páginas y resaltados salen en un solo archivo Markdown.

## Míralo en acción

### 1. Guarda un artículo con su dirección

Pulsa `Save a page`, pega la dirección y pulsa `Save`. Tu servidor conserva el texto legible, sin menús ni publicidad.

<p align="center"><img src="step-1.png" alt="La biblioteca de page-larder mientras el servidor obtiene una página que se está guardando" width="860"></p>

### 2. Sigue en tu frase

La biblioteca muestra en letras grandes la frase donde te quedaste. Púlsala y volverás a estar en medio del texto.

<p align="center"><img src="step-2.png" alt="La biblioteca de page-larder: la frase donde te quedaste en letras grandes, con un cursor azul delante, y debajo la lista de páginas guardadas" width="860"></p>

### 3. Marca lo que quieras conservar

Pulsa `Mark passages` y después una frase. Añade un comentario si quieres y guarda el resaltado.

<p align="center"><img src="step-3.png" alt="La vista de lectura con una frase elegida, la misma frase mostrada como el pasaje que se va a marcar, un campo para un comentario y la opción de guardar o cancelar" width="860"></p>

### 4. Vuelve a hallarlo

`Search` busca en los títulos y los textos. Pulsa una frase encontrada y la página se abrirá en ese lugar.

<p align="center"><img src="step-4.png" alt="Resultados de búsqueda: el número de páginas encontradas y cada página con sus frases coincidentes, con las palabras encontradas marcadas" width="860"></p>

## Instalación

Necesitas [Docker](https://docs.docker.com/get-started/get-docker/).

```sh
git clone https://github.com/eastrouter-ai/page-larder && cd page-larder && docker compose up
```

El primer arranque compila la aplicación y puede tardar unos minutos. Después, abre `http://localhost:4000`.

## Qué no hace

No hay aplicaciones para teléfonos ni extensión para el navegador. No conserva imágenes, no lee en voz alta, no comparte páginas ni usa IA.

No puede obtener páginas que exigen iniciar sesión. Las páginas que necesitan JavaScript dan poco texto o ninguno.

## Guía

Los ajustes, tus datos, el desarrollo y mucho más están en la [guía](../../GUIDE.md) (en inglés).

---

Una versión de código abierto de Acme Reader, sin relación con Acme Inc.

Creado por [EastRouter](https://eastrouter.com/?utm_source=github&utm_campaign=oss-page-larder)

Publicado tal cual por un proceso automático y sin mantenimiento.

Licencia: [MIT](../../LICENSE)
