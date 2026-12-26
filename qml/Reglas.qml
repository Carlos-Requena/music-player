pragma Singleton
import QtQuick
import app.musicplayer

// Las listas que se hacen solas, dichas en una frase. Cada regla es un trozo con sus fichas (lo que se pulsa
// para cambiarlo) y aquí se juntan con los conectores de cada idioma: en español e inglés, lo que califica a
// la canción («de LiSA», «en japonés») va pegado a ella y las oraciones («que he oído…») detrás, con comas y
// una «y» al final; en japonés, todo va delante de 曲. Lo que entra en cada lista lo calcula
// `historia::analitica::reglas`.
QtObject {
    id: root

    // Lo que ofrece «+ otra regla», con su valor de entrada. Las que se pueden repetir, `varias`.
    readonly property var tipos: {
        const out = [
            { id: "veces", label: Theme.t("Cuántas veces la he oído"), regla: { que: "veces", modo: "mas", n: 10 } },
            { id: "ultima-no", label: Theme.t("Hace tiempo que no suena"), regla: { que: "ultima", modo: "no", n: 3, unidad: "meses" } },
            { id: "ultima-si", label: Theme.t("Ha sonado hace poco"), regla: { que: "ultima", modo: "si", n: 2, unidad: "semanas" } },
            { id: "primera-si", label: Theme.t("Descubierta hace poco"), regla: { que: "primera", modo: "si", n: 2, unidad: "meses" } },
            { id: "primera-no", label: Theme.t("Descubierta hace tiempo"), regla: { que: "primera", modo: "no", n: 1, unidad: "anos" } },
            { id: "epoca", label: Theme.t("Sonó en una época"), regla: { que: "epoca", valor: "ano-pasado" } },
            { id: "hora", label: Theme.t("A qué hora suena"), regla: { que: "hora", valor: "noche" } },
            { id: "idioma", label: Theme.t("Idioma"), regla: { que: "idioma", valor: "japones" } }
        ]
        const artistas = Catalog.lee(Historia.artistasJson).lista || []
        if (artistas.length)
            out.push({ id: "artista", label: Theme.t("Artista"), regla: { que: "artista", valor: artistas[0].nombre } })
        if (Catalog.etiquetas.length) {
            out.push({ id: "etiqueta-si", varias: true, label: Theme.t("Con una etiqueta"), regla: { que: "etiqueta", modo: "si", valor: Catalog.etiquetas[0].nombre } })
            out.push({ id: "etiqueta-no", varias: true, label: Theme.t("Sin una etiqueta"), regla: { que: "etiqueta", modo: "no", valor: Catalog.etiquetas[0].nombre } })
        }
        out.push({ id: "salto", label: Theme.t("Si me la salto"), regla: { que: "salto", modo: "si" } })
        out.push({ id: "dispositivo", label: Theme.t("Dónde la he oído"), regla: { que: "dispositivo", valor: "movil" } })
        out.push({ id: "descargada", label: Theme.t("Descargada"), regla: { que: "descargada", modo: "si" } })
        return out
    }
    function tipoDe(regla) {
        return ["ultima", "primera", "etiqueta"].indexOf(regla.que) >= 0 ? regla.que + "-" + regla.modo : regla.que
    }
    // Las que aún caben en una lista.
    function libres(reglas) {
        return tipos.filter(t => t.varias || !reglas.some(r => tipoDe(r) === t.id))
    }

    readonly property var ejemplos: [
        { nombre: Theme.t("Las que echo de menos"), orden: "olvidadas", tope: 50,
          reglas: [{ que: "veces", modo: "mas", n: 10 }, { que: "ultima", modo: "no", n: 6, unidad: "meses" }] },
        { nombre: Theme.t("Recién descubiertas"), orden: "oidas", tope: 50, reglas: [{ que: "primera", modo: "si", n: 2, unidad: "meses" }] },
        { nombre: Theme.t("De madrugada"), orden: "azar", tope: 50, reglas: [{ que: "hora", valor: "madrugada" }] }
    ]

    readonly property var unidades: ["dias", "semanas", "meses", "anos"]
    function unidad(cual, n) {
        const una = n === 1
        return cual === "dias" ? (una ? Theme.t("día") : Theme.t("días")) : cual === "semanas" ? (una ? Theme.t("semana") : Theme.t("semanas"))
             : cual === "anos" ? (una ? Theme.t("año") : Theme.t("años")) : una ? Theme.t("mes") : Theme.t("meses")
    }
    function epoca(valor) {
        const p = valor.split(":")
        return valor === "este-mes" ? Theme.t("este mes") : valor === "este-ano" ? Theme.t("este año") : valor === "ano-pasado" ? Theme.t("el año pasado")
             : p[0] === "verano" ? Theme.tf("el verano de {0}", p[1]) : p[0] === "mes" ? Theme.tf("durante {0}", Theme.mes(p[1])) : Theme.tf("en el año {0}", p[1])
    }
    readonly property var epocas: {
        const este = new Date().getFullYear(), out = ["este-mes", "este-ano", "ano-pasado"]
        for (let a = este; a > este - 3; --a)
            out.push("verano:" + a)
        for (let a = este - 2; a > este - 10; --a)
            out.push("ano:" + a)
        return out
    }
    readonly property var horas: ({ madrugada: Theme.t("de madrugada"), manana: Theme.t("por la mañana"), tarde: Theme.t("por la tarde"), noche: Theme.t("por la noche") })
    readonly property var idiomas: ({ japones: Theme.t("japonés"), coreano: Theme.t("coreano"), kanji: Theme.t("chino o japonés (kanji)"), latino: Theme.t("alfabeto latino"), otro: Theme.t("otros alfabetos") })
    readonly property var aparatos: ({ movil: Theme.t("el móvil"), mac: Theme.t("el Mac"), windows: Theme.t("Windows"), linux: Theme.t("Linux") })
    readonly property var modosVeces: ({ mas: Theme.t("más de"), menos: Theme.t("menos de"), una: Theme.t("solo una vez") })
    readonly property var saltos: ({ si: Theme.t("me salto a menudo"), no: Theme.t("no me salto nunca") })
    readonly property var descargas: ({ si: Theme.t("descargadas"), no: Theme.t("sin descargar") })
    readonly property var ordenes: ({ oidas: Theme.t("de más a menos oídas"), olvidadas: Theme.t("de más a menos olvidadas"), azar: Theme.t("al azar, distintas cada día") })
    readonly property var topes: [25, 50, 100, 0]
    function tope(n) {
        return n > 0 ? Theme.tf("{0} como mucho", n) : Theme.t("todas")
    }

    // Las opciones de una ficha para el menú: `[{ id, label }]`.
    function opciones(ficha, regla) {
        const de = mapa => Object.keys(mapa).map(id => ({ id: id, label: mapa[id] }))
        switch (ficha.campo) {
        case "orden": return de(ordenes)
        case "tope": return topes.map(n => ({ id: String(n), label: tope(n) }))
        case "unidad": return unidades.map(u => ({ id: u, label: unidad(u, regla.n) }))
        case "modo": return de(regla.que === "veces" ? modosVeces : regla.que === "salto" ? saltos : descargas)
        }
        return regla.que === "epoca" ? epocas.map(e => ({ id: e, label: epoca(e) }))
             : regla.que === "hora" ? de(horas) : regla.que === "idioma" ? de(idiomas) : regla.que === "dispositivo" ? de(aparatos)
             : regla.que === "etiqueta" ? Catalog.etiquetas.map(e => ({ id: e.nombre, label: e.nombre }))
             : (Catalog.lee(Historia.artistasJson).lista || []).map(a => ({ id: a.nombre, label: a.nombre }))
    }

    // Una regla como plantilla con huecos y las fichas que van en ellos. `tras`: la regla de delante.
    function trozo(regla, tras) {
        const f = (campo, label, numero) => ({ campo: campo, label: label, numero: numero === true })
        const tiempo = [f("n", String(regla.n), true), f("unidad", unidad(regla.unidad, regla.n))]
        switch (regla.que) {
        case "veces":
            return regla.modo === "una" ? { texto: Theme.t("que he oído {0}"), fichas: [f("modo", modosVeces.una)] }
                                        : { texto: Theme.t("que he oído {0} {1} veces"), fichas: [f("modo", modosVeces[regla.modo]), f("n", String(regla.n), true)] }
        case "ultima":
            return { texto: regla.modo === "si" ? Theme.t("que han sonado hace menos de {0} {1}")
                          : tras && tras.que === "veces" ? Theme.t("pero no en {0} {1}") : Theme.t("que no suenan desde hace {0} {1}"), fichas: tiempo }
        case "primera":
            return { texto: regla.modo === "si" ? Theme.t("que descubrí hace menos de {0} {1}") : Theme.t("que descubrí hace más de {0} {1}"), fichas: tiempo }
        case "epoca": return { texto: Theme.t("que sonaron {0}"), fichas: [f("valor", epoca(regla.valor))] }
        case "hora": return { texto: Theme.t("que suelen sonar {0}"), fichas: [f("valor", horas[regla.valor] || regla.valor)] }
        case "salto": return { texto: Theme.t("que {0}"), fichas: [f("modo", saltos[regla.modo])] }
        case "dispositivo": return { texto: Theme.t("que han sonado en {0}"), fichas: [f("valor", aparatos[regla.valor] || regla.valor)] }
        case "artista": return { texto: Theme.t("de {0}"), fichas: [f("valor", regla.valor)] }
        case "idioma": return { texto: Theme.t("en {0}"), fichas: [f("valor", idiomas[regla.valor] || regla.valor)] }
        case "etiqueta": return { texto: regla.modo === "no" ? Theme.t("sin la etiqueta {0}") : Theme.t("con la etiqueta {0}"), fichas: [f("valor", regla.valor)] }
        case "descargada": return { texto: Theme.t("que están {0}"), fichas: [f("modo", descargas[regla.modo])] }
        }
        return null
    }

    // En qué orden se dicen, para que la frase se lea bien se pongan como se pongan.
    readonly property var pegadas: ["artista", "idioma", "etiqueta"]
    readonly property var oraciones: ["veces", "ultima", "primera", "epoca", "hora", "salto", "dispositivo", "descargada"]

    // La frase entera: trozos `{ texto }` y `{ ficha, regla }` (el sitio de la regla en `lista.reglas`; -1, el
    // orden o el tope), en orden. `conMas`: el hueco de «+ otra regla».
    function frase(lista, conMas) {
        const reglas = lista.reglas.map((r, i) => ({ r: r, i: i })), ingles = Theme.lang === "en", japones = Theme.lang === "ja"
        const turno = (orden, x) => orden.indexOf(x.r.que) + ((x.r.modo === "no") === (x.r.que === "etiqueta") ? 0.5 : 0)
        const juntas = reglas.filter(x => pegadas.indexOf(x.r.que) >= 0).sort((a, b) => turno(pegadas, a) - turno(pegadas, b))
        const sueltas = reglas.filter(x => oraciones.indexOf(x.r.que) >= 0).sort((a, b) => turno(oraciones, a) - turno(oraciones, b))
        const out = []
        const mete = (x, tras) => {
            const t = trozo(x.r, tras)
            for (const parte of t.texto.split(/(\{\d\})/)) {
                const hueco = parte.match(/^\{(\d)\}$/)
                if (hueco)
                    out.push({ ficha: t.fichas[Number(hueco[1])], regla: x.i })
                else if (parte !== "")
                    out.push({ texto: parte })
            }
            return t.texto
        }
        const dicen = texto => out.push({ texto: texto })
        if (japones) {
            sueltas.forEach((x, k) => { if (k > 0) dicen("、"); mete(x, k > 0 ? sueltas[k - 1].r : null) })
            juntas.forEach(x => mete(x, null))
            dicen("曲")
            if (conMas)
                out.push({ mas: true })
            dicen("。")
        } else {
            dicen(Theme.t("Canciones"))
            juntas.forEach((x, k) => {
                // Dos etiquetas seguidas: «con la etiqueta A y sin la etiqueta B».
                dicen(k > 0 && x.r.que === "etiqueta" && juntas[k - 1].r.que === "etiqueta" ? (ingles ? " and " : " y ") : " ")
                mete(x, null)
            })
            sueltas.forEach((x, k) => {
                const tras = k > 0 ? sueltas[k - 1].r : null
                const pero = x.r.que === "ultima" && x.r.modo === "no" && tras !== null && tras.que === "veces"
                dicen(k === 0 ? " " : pero ? ", " : k === sueltas.length - 1 ? (ingles ? ", and " : " y ") : ", ")
                mete(x, tras)
            })
            if (conMas) {
                dicen(" ")
                out.push({ mas: true })
            }
            dicen(". ")
        }
        const fin = Theme.t("Van {0}, {1}.")
        for (const parte of fin.split(/(\{\d\})/)) {
            if (parte === "{0}")
                out.push({ ficha: { campo: "orden", label: ordenes[lista.orden] || ordenes.oidas }, regla: -1 })
            else if (parte === "{1}")
                out.push({ ficha: { campo: "tope", label: tope(lista.tope) }, regla: -1 })
            else if (parte !== "")
                dicen(parte)
        }
        return out
    }

    // Las reglas como texto seguido, sin el orden ni el tope: el subtítulo de la lista abierta.
    function resumen(lista) {
        const trozos = frase(Object.assign({}, lista, { reglas: lista.reglas || [] }), false), fin = trozos.findIndex(p => p.regla === -1)
        const texto = trozos.slice(0, fin).map(p => p.texto !== undefined ? p.texto : p.ficha.label).join("")
        return texto.slice(0, Math.max(texto.lastIndexOf(". "), texto.lastIndexOf("。")))
    }
}
