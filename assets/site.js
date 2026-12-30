{
  const PREVIA = window.VISTA_PREVIA === true;
  const $ = (s, e = document) => e.querySelector(s);
  const ERRORES = {
    correo_invalido: 'Revisá el correo: parece incompleto.',
    juegos_invalidos: 'Elegí al menos un juego.',
    pruebas_invalidas: 'Elegí al menos un tipo de prueba.',
    texto_invalido: 'Contanos un poco más: entre 10 y 400 letras.',
    demasiados_intentos: 'Hiciste muchos envíos seguidos. Probá de nuevo en una hora.',
  };

  async function llamar(funcion, datos) {
    if (PREVIA) return funcion === 'web_ideas' ? [] : 'ok';
    const r = await fetch(`${ROFY.url}/rest/v1/rpc/${funcion}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', apikey: ROFY.clave },
      body: JSON.stringify(datos),
    });
    const cuerpo = await r.json().catch(() => null);
    if (!r.ok) throw new Error(cuerpo?.message || 'red');
    return cuerpo;
  }

  // Identificador al azar para contar un voto por persona. No dice quién es.
  function votante() {
    try {
      let v = localStorage.getItem('rofy_votante');
      if (!v) localStorage.setItem('rofy_votante', (v = crypto.randomUUID()));
      return v;
    } catch { return (window.__v ||= crypto.randomUUID()); }
  }

  function enviar(form, preparar, listo) {
    form?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const aviso = $('.aviso', form), boton = $('button[type=submit]', form);
      const decir = (t, mal) => { aviso.textContent = t; aviso.classList.toggle('mal', !!mal); };
      if (form.sitio.value) return; // campo trampa para robots
      const [funcion, datos, falta] = preparar(new FormData(form));
      if (falta) return decir(ERRORES[falta], true);
      boton.disabled = true; decir('Enviando…');
      try {
        await llamar(funcion, datos);
        form.reset();
        decir(PREVIA ? 'Vista previa: así se ve al enviar, pero no se guardó nada.' : listo);
      } catch (err) {
        decir(ERRORES[err.message] || 'No se pudo enviar. Revisá tu conexión y probá de nuevo.', true);
      } finally { boton.disabled = false; }
    });
  }

  enviar($('#inscripcion'), (f) => {
    const juegos = f.getAll('juego'), pruebas = f.getAll('prueba');
    return ['web_inscribir', {
      p_correo: f.get('correo'), p_juegos: juegos, p_pruebas: pruebas, p_android: f.has('android'),
      p_origen: new URLSearchParams(location.search).get('de') || document.body.dataset.juego || 'portada',
    }, !juegos.length ? 'juegos_invalidos' : !pruebas.length ? 'pruebas_invalidas' : null];
  }, '¡Listo! Te escribimos cuando abra la próxima prueba.');

  const juego = document.body.dataset.juego;
  enviar($('#idea'), (f) => ['web_proponer', { p_juego: juego, p_tipo: f.get('tipo'), p_texto: f.get('texto') },
    f.get('texto').trim().length < 10 ? 'texto_invalido' : null],
  '¡Gracias! La revisamos y, si se publica, vas a poder votarla acá.');

  const lista = $('#lista-ideas');
  if (lista) {
    const TIPO = { mejora: 'Mejora', molestia: 'Algo que molesta', pagaria: 'Pagaría por esto' };
    const ESTADO = { publicada: 'En votación', aprobada: 'Aprobada', 'en-demo': 'Ya está en la demo', lista: 'Ya está en el juego' };
    const vacio = $('#sin-ideas');
    llamar('web_ideas', { p_juego: juego, p_votante: votante() }).then((ideas) => {
      vacio.hidden = ideas.length > 0;
      for (const i of ideas) {
        const li = document.createElement('li'), t = document.createElement('div'), s = document.createElement('small');
        t.textContent = i.texto; s.textContent = `${TIPO[i.tipo]} · ${ESTADO[i.estado]}`; t.append(s);
        const b = document.createElement('button');
        const pintar = (n, si) => { b.textContent = `▲ ${n}`; b.setAttribute('aria-pressed', si); b.setAttribute('aria-label', `Votar. ${n} votos`); };
        b.className = 'voto'; b.type = 'button'; pintar(i.votos, i.votada);
        b.disabled = i.estado !== 'publicada';
        b.onclick = async () => {
          if (b.getAttribute('aria-pressed') === 'true') return;
          b.disabled = true;
          try { pintar(await llamar('web_votar', { p_idea: i.id, p_votante: votante() }), true); }
          catch { b.title = 'No se pudo votar. Probá de nuevo.'; }
          b.disabled = false;
        };
        li.append(t, b); lista.append(li);
      }
    }).catch(() => { vacio.textContent = 'No se pudieron cargar las ideas. Probá más tarde.'; });
  }

  // Los reels se reproducen solos, sin sonido, mientras se ven en pantalla.
  if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
    const mirar = new IntersectionObserver((vistos) => {
      for (const v of vistos) v.isIntersecting ? v.target.play().catch(() => {}) : v.target.pause();
    }, { threshold: 0.5 });
    document.querySelectorAll('.reel').forEach((v) => mirar.observe(v));
  }
}
