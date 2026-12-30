# rofystudios.github.io

Web de Rofy Studios: portada, una página por juego, inscripción a pruebas, ideas y votos. HTML, CSS y JavaScript sin compilación.

- `index.html`, `rummiando/`, `maxima-categoria/`, `robots/` (la dirección no usa el nombre comercial porque todavía es provisorio), `privacidad.html`.
- `assets/site.css` y `assets/site.js`: estilo y formularios. `assets/config.js`: conexión con Supabase (clave pública).
- `supabase/web.sql`: tablas privadas y funciones `web_*`. Hay que ejecutarlo **antes** de publicar. Se puede repetir sin perder datos.
- No mover `app-ads.txt` ni las páginas legales de `rummiando/`: las usan AdMob y Google Play.

Enlaces de los reels: agregar `?de=instagram-01` para saber qué publicación trajo cada registro.

Publicar una idea para que se vote (Supabase → SQL Editor):
`update web.ideas set estado = 'publicada' where id = '…';`
Estados: `nueva`, `publicada`, `aprobada`, `en-demo`, `lista`, `descartada`.
