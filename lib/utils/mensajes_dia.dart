import 'lima_time.dart';

/// Tipo de mensaje del inicio del día.
enum CategoriaMensaje { motivacion, gratitud, bendicion, camino }

extension CategoriaMensajeX on CategoriaMensaje {
  String get etiqueta => switch (this) {
        CategoriaMensaje.motivacion => 'Motivación',
        CategoriaMensaje.gratitud => 'Gratitud a Dios',
        CategoriaMensaje.bendicion => 'Bendición',
        CategoriaMensaje.camino => 'Cuidado en el camino',
      };
}

class MensajeDia {
  final CategoriaMensaje categoria;
  final String emoji;
  final String texto;
  const MensajeDia(this.categoria, this.emoji, this.texto);
}

const _m = CategoriaMensaje.motivacion;
const _g = CategoriaMensaje.gratitud;
const _b = CategoriaMensaje.bendicion;
const _c = CategoriaMensaje.camino;

const _motivacion = <MensajeDia>[
  MensajeDia(_m, '💪', 'Cada carrera es un paso más hacia tus metas. ¡Hoy vas a lograr algo grande!'),
  MensajeDia(_m, '🚀', 'Empieza el día con ganas: lo que siembras hoy con esfuerzo lo cosechas mañana.'),
  MensajeDia(_m, '🔥', 'No esperes un día perfecto, haz que este sea un gran día. ¡Tú puedes!'),
  MensajeDia(_m, '🏍️', 'Tu trabajo honrado sostiene a tu familia. ¡Siéntete orgulloso de cada carrera!'),
  MensajeDia(_m, '🌟', 'Los grandes resultados se construyen con pequeñas carreras, una tras otra.'),
  MensajeDia(_m, '😄', 'Una sonrisa al pasajero vale más que cualquier propina. ¡Contagia buena energía!'),
  MensajeDia(_m, '🎯', 'Ponte una meta para hoy y ve por ella. Lo que te propones con constancia, se logra.'),
  MensajeDia(_m, '⏰', 'Madrugar con propósito es el primer paso del éxito. ¡Buen inicio de jornada!'),
  MensajeDia(_m, '🌱', 'Si hoy el día empieza lento, no te desanimes: las mejores carreras llegan cuando menos lo esperas.'),
  MensajeDia(_m, '🏆', 'La constancia le gana al talento. Sigue firme, tu esfuerzo siempre tiene recompensa.'),
  MensajeDia(_m, '💚', 'Cuida tu moto, cuida tu ánimo y cuida tu bolsillo. ¡Ahorrar un poquito cada día suma mucho!'),
  MensajeDia(_m, '☀️', 'Hoy es una nueva oportunidad. Lo de ayer ya pasó: ¡a por un día excelente!'),
  MensajeDia(_m, '🙌', 'No hay trabajo pequeño cuando se hace con honestidad. ¡Tú eres un luchador!'),
  MensajeDia(_m, '🧠', 'Piensa en grande, empieza con lo que tienes y avanza un poco cada día.'),
  MensajeDia(_m, '🚦', 'Paciencia y buena actitud: así se ganan clientes que vuelven y te recomiendan.'),
  MensajeDia(_m, '📈', 'Lo que mides, mejora. Anota tus carreras y verás cómo crece tu negocio.'),
  MensajeDia(_m, '🤝', 'Tu buen trato es tu mejor publicidad. Un cliente contento trae a otro.'),
  MensajeDia(_m, '⚡', 'La energía con la que empiezas el día marca el resultado. ¡Arranca con todo!'),
  MensajeDia(_m, '🌈', 'Después de la tormenta sale el sol. Si ayer fue duro, hoy puede ser tu mejor día.'),
  MensajeDia(_m, '🛣️', 'El camino se hace andando. Un kilómetro a la vez, una carrera a la vez.'),
  MensajeDia(_m, '👏', 'Tu sacrificio de hoy es la tranquilidad de tu familia mañana. ¡Gracias por tu esfuerzo!'),
  MensajeDia(_m, '💎', 'Los que no se rinden son los que llegan. Tú eres uno de ellos.'),
  MensajeDia(_m, '🍀', 'La suerte favorece al que trabaja con ganas. ¡Sal a buscarla!'),
  MensajeDia(_m, '📝', 'Un buen día empieza con un buen plan: revisa tus gastos y marca tu meta de hoy.'),
  MensajeDia(_m, '🌅', 'Cada amanecer es una página en blanco. Escribe hoy una gran historia de esfuerzo.'),
  MensajeDia(_m, '🦾', 'Eres más fuerte de lo que crees. Los retos de hoy te preparan para las metas de mañana.'),
  MensajeDia(_m, '🏁', 'No compares tu comienzo con el final de otros. Tu ritmo también te lleva a la meta.'),
  MensajeDia(_m, '😎', 'Trabaja con alegría: la actitud con la que sales a la calle se nota en cada pasajero.'),
  MensajeDia(_m, '🎉', 'Hoy puede ser el día de tu mejor carrera. ¡Sal con fe y con ganas!'),
  MensajeDia(_m, '💡', 'Ahorrar es ganar dos veces. Aparta hoy aunque sea un poquito para tus sueños.'),
  MensajeDia(_m, '🧭', 'Sabes a dónde vas y por qué lo haces. Eso te da fuerzas cuando el día se pone difícil.'),
  MensajeDia(_m, '🥇', 'La disciplina de hoy es la libertad de mañana. ¡Vamos con todo!'),
  MensajeDia(_m, '🌻', 'Agradece lo que tienes, trabaja por lo que quieres y disfruta el camino.'),
  MensajeDia(_m, '🙂', 'Un día malo no es una mala vida. Respira, sigue adelante y confía en lo que viene.'),
];

const _gratitud = <MensajeDia>[
  MensajeDia(_g, '🙏', 'Gracias, Dios mío, por un nuevo día de vida, salud y trabajo. Todo lo bueno viene de Ti.'),
  MensajeDia(_g, '❤️', 'Gracias, Señor, por mi familia, por mi moto y por la oportunidad de trabajar hoy.'),
  MensajeDia(_g, '🌅', '“Este es el día que hizo Jehová; nos gozaremos y alegraremos en él.” (Salmo 118:24)'),
  MensajeDia(_g, '🕊️', 'Gracias, Padre, por cada carrera, por cada pasajero y por el pan de cada día en mi mesa.'),
  MensajeDia(_g, '✨', '“Alabad a Jehová, porque él es bueno; porque para siempre es su misericordia.” (Salmo 107:1)'),
  MensajeDia(_g, '🙌', 'Gracias, Dios, porque cuando pensé que no alcanzaba, Tú proveíste. ¡Eres fiel!'),
  MensajeDia(_g, '☀️', 'Señor, gracias por despertarme hoy. Que cada paso y cada carrera sean para Tu gloria.'),
  MensajeDia(_g, '💛', '“Dad gracias en todo, porque esta es la voluntad de Dios para con vosotros.” (1 Tesalonicenses 5:18)'),
  MensajeDia(_g, '🌿', 'Gracias, Dios, por la salud, por la fuerza de mis manos y por cada día de trabajo honrado.'),
  MensajeDia(_g, '🏡', 'Gracias, Señor, por mi hogar y por los que me esperan en casa. Cuídalos mientras trabajo.'),
  MensajeDia(_g, '🌤️', '“Por la misericordia de Jehová no hemos sido consumidos… nuevas son cada mañana; grande es tu fidelidad.” (Lamentaciones 3:22-23)'),
  MensajeDia(_g, '🙏', 'Padre celestial, gracias por los clientes que me das cada día. Que todos lleguen a salvo a su destino.'),
  MensajeDia(_g, '💫', 'Gracias, Dios, por las puertas que abriste y también por las que cerraste. Tus planes son mejores.'),
  MensajeDia(_g, '🌸', 'Gracias, Señor, por tu amor que no falla y por tu cuidado que no me abandona.'),
  MensajeDia(_g, '🍞', 'Gracias, Dios, por darme hoy el pan de cada día. Nada me falta contigo.'),
  MensajeDia(_g, '🎶', '“Entrad por sus puertas con acción de gracias.” (Salmo 100:4) ¡Empieza el día agradeciendo!'),
  MensajeDia(_g, '🕯️', 'Gracias, Señor, por protegerme ayer en el camino. Hoy también confío en Ti.'),
  MensajeDia(_g, '🥹', 'Dios mío, gracias por cada amigo, cada cliente y cada persona buena que pones en mi camino.'),
  MensajeDia(_g, '🌄', 'Gracias, Padre, por las oportunidades de hoy. Ayúdame a aprovecharlas con honestidad y alegría.'),
  MensajeDia(_g, '💚', 'Gracias, Dios, porque aun en los días difíciles, Tú sostienes mis fuerzas.'),
  MensajeDia(_g, '🙏', 'Gracias, Señor, por darme trabajo cuando otros lo buscan. Que nunca me falte ni lo desprecie.'),
  MensajeDia(_g, '☁️', 'Gracias, Dios, por la lluvia y por el sol: todo lo que envías tiene un propósito.'),
  MensajeDia(_g, '🤲', 'Señor, gracias por lo que tengo, por lo que viene y por lo que aún no veo. Confío en Ti.'),
  MensajeDia(_g, '🌟', 'Gracias, Padre, porque cada carrera es una bendición y cada pasajero, una oportunidad de servir.'),
  MensajeDia(_g, '💐', 'Dios, gracias por la vida, por el aire que respiro y por otra jornada para trabajar con honra.'),
  MensajeDia(_g, '⛪', 'Gracias, Señor Jesús, por Tu amor y por acompañarme en cada calle y cada esquina.'),
  MensajeDia(_g, '🧡', 'Gracias, Dios, por mi salud, por mi moto, por mis clientes y por el sustento de hoy. ¡Todo es regalo Tuyo!'),
  MensajeDia(_g, '🌾', 'Gracias, Padre, porque lo que sembré con esfuerzo, Tú lo haces crecer a su tiempo.'),
];

const _bendicion = <MensajeDia>[
  MensajeDia(_b, '🙏', 'Que Dios bendiga tu día, tus manos y cada carrera que hagas. ¡Que todo salga bien!'),
  MensajeDia(_b, '✨', '“Jehová te bendiga, y te guarde; Jehová haga resplandecer su rostro sobre ti.” (Números 6:24-25)'),
  MensajeDia(_b, '🕊️', 'Dios te bendiga hoy y te llene de paz, salud y buenos clientes. ¡Que tengas una jornada hermosa!'),
  MensajeDia(_b, '🌈', '“Bendito serás en tu entrar, y bendito en tu salir.” (Deuteronomio 28:6)'),
  MensajeDia(_b, '💛', 'Que la mano de Dios te guíe en cada calle y te lleve siempre de vuelta a casa sano y salvo.'),
  MensajeDia(_b, '🙌', 'Hoy pido a Dios que bendiga tu trabajo, multiplique tu esfuerzo y no te falte nada en tu hogar.'),
  MensajeDia(_b, '🌟', '“Mi Dios, pues, suplirá todo lo que os falta conforme a sus riquezas en gloria.” (Filipenses 4:19)'),
  MensajeDia(_b, '🏍️', 'Dios bendiga tu moto, tu camino y tu destino. Que hoy sea un día lleno de favor.'),
  MensajeDia(_b, '☀️', 'Que Dios te regale un día de abundancia, alegría y carreras buenas. ¡Bendecido día!'),
  MensajeDia(_b, '🤲', '“Encomienda a Jehová tu camino, y confía en él; y él hará.” (Salmo 37:5)'),
  MensajeDia(_b, '🛡️', 'Que Dios te cubra con su manto de protección y aparte de ti todo peligro. Ve tranquilo.'),
  MensajeDia(_b, '💫', 'Que el Señor te dé fuerzas cuando estés cansado, paciencia cuando haya tráfico y alegría cuando termine el día.'),
  MensajeDia(_b, '🌻', 'Dios bendiga a tu familia, a tu esposa o esposo, a tus hijos y a todos los que quieres. ¡Feliz día!'),
  MensajeDia(_b, '🕯️', '“Jehová es mi pastor; nada me faltará.” (Salmo 23:1) Que hoy sientas Su cuidado en cada paso.'),
  MensajeDia(_b, '🌿', 'Que Dios abra puertas que nadie pueda cerrar y te traiga los clientes que necesitas hoy.'),
  MensajeDia(_b, '💚', 'Que Dios te dé sabiduría para decidir, prudencia al manejar y buen corazón con todos.'),
  MensajeDia(_b, '🙏', 'Que la paz de Dios, que sobrepasa todo entendimiento, guarde tu corazón durante todo el día.'),
  MensajeDia(_b, '🎁', 'Dios te bendiga con salud, con trabajo y con un hogar lleno de amor. ¡Hoy es un buen día para dar gracias!'),
  MensajeDia(_b, '✝️', '“La bendición de Jehová es la que enriquece, y no añade tristeza con ella.” (Proverbios 10:22)'),
  MensajeDia(_b, '🌄', 'Que al caer la tarde puedas decir: “Gracias, Dios, por este día”. ¡Bendiciones en cada carrera!'),
  MensajeDia(_b, '🧡', 'Dios te bendiga, trabajador incansable. Que tu esfuerzo se vea recompensado y vuelvas a casa con la alegría de la tarea cumplida.'),
  MensajeDia(_b, '🙌', 'Que el Señor multiplique cada sol que ganes y cada sol que ahorres. ¡Prosperidad para tu hogar!'),
  MensajeDia(_b, '🌟', '“Jehová hará que tus pensamientos sean afirmados cuando le encomiendes tus obras.” (Proverbios 16:3)'),
  MensajeDia(_b, '🕊️', 'Dios te llene hoy de paz interior: que nada te quite la calma ni la sonrisa.'),
  MensajeDia(_b, '🌺', 'Bendiciones para ti y para todos tus pasajeros de hoy. Que cada uno llegue bien a su destino.'),
  MensajeDia(_b, '💎', 'Que Dios te dé un corazón agradecido, unas manos trabajadoras y una vida llena de bendiciones.'),
  MensajeDia(_b, '⭐', 'Que Dios te acompañe de la mañana a la noche y te regale un día tranquilo, próspero y lleno de paz.'),
  MensajeDia(_b, '🏡', 'Que no falte pan en tu mesa, paz en tu casa ni fe en tu corazón. ¡Dios te bendice!'),
  MensajeDia(_b, '🤗', 'Hoy Dios tiene cosas buenas preparadas para ti. Sal con fe y recíbelas con gratitud.'),
  MensajeDia(_b, '🌅', 'Que el sol de este nuevo día traiga a tu vida nuevas oportunidades y bendiciones sin medida.'),
  MensajeDia(_b, '🔆', '“Jehová es mi luz y mi salvación; ¿de quién temeré?” (Salmo 27:1) ¡Ve confiado!'),
  MensajeDia(_b, '🌹', 'Que Dios convierta cada dificultad de hoy en una bendición y cada carrera en una alegría.'),
  MensajeDia(_b, '🙏', 'Dios te guarde, te cuide y te bendiga hoy y siempre. ¡Que tengas un día maravilloso!'),
];

const _camino = <MensajeDia>[
  MensajeDia(_c, '🛡️', '“Jehová guardará tu salida y tu entrada desde ahora y para siempre.” (Salmo 121:8)'),
  MensajeDia(_c, '🪖', 'Antes de salir, ponte el casco y encomiéndate a Dios. Tu vida vale más que cualquier carrera.'),
  MensajeDia(_c, '😇', '“A sus ángeles mandará acerca de ti, que te guarden en todos tus caminos.” (Salmo 91:11)'),
  MensajeDia(_c, '🚦', 'Respeta las señales y maneja con calma: llegar bien es lo más importante. ¡Dios te cuide!'),
  MensajeDia(_c, '🏍️', 'No hay apuro que valga una caída. Maneja con prudencia y confía en que todo llegará a su tiempo.'),
  MensajeDia(_c, '🌧️', 'Si hay lluvia o pista resbalosa, baja la velocidad. Dios cuida al que se cuida.'),
  MensajeDia(_c, '🙏', 'Señor, guía mis manos en el manubrio y mis ojos en la pista. Que hoy vuelva a casa sano y salvo.'),
  MensajeDia(_c, '👀', 'Mira bien antes de cruzar, usa tus luces y sé amable con otros conductores. ¡Un camino seguro es de todos!'),
  MensajeDia(_c, '🔧', 'Una moto revisada es una moto segura. Chequea frenos, llantas y luces antes de salir.'),
  MensajeDia(_c, '❤️', 'Alguien te espera en casa. Maneja pensando en ellos: tu familia te necesita sano.'),
  MensajeDia(_c, '😌', 'Si te sientes cansado, descansa un momento. Un breve descanso también es seguridad.'),
  MensajeDia(_c, '✨', '“No temas, porque yo estoy contigo; no desmayes, porque yo soy tu Dios que te esfuerzo.” (Isaías 41:10)'),
  MensajeDia(_c, '🛣️', 'Que Dios abra tu camino, aleje el peligro y te rodee de buenos conductores. ¡Buen viaje de trabajo!'),
  MensajeDia(_c, '⛽', 'Revisa que tengas gasolina y sal con calma. La prisa es mala consejera en la pista.'),
  MensajeDia(_c, '🕊️', 'Que la paz de Dios maneje contigo: sin prisa, sin enojo y con mucha paciencia.'),
  MensajeDia(_c, '🌙', 'Si trabajas de noche, extrema precauciones: buena luz, buena atención y mucha fe. ¡Dios te acompaña!'),
  MensajeDia(_c, '🤝', 'Sé amable con tus pasajeros y respetuoso con los demás: el buen trato también cuida el camino.'),
  MensajeDia(_c, '🙌', '“Esfuérzate y sé valiente; no temas ni desmayes, porque Jehová tu Dios estará contigo.” (Josué 1:9)'),
  MensajeDia(_c, '📵', 'Guarda el celular mientras manejas. Un mensaje puede esperar, tu vida no.'),
  MensajeDia(_c, '🌤️', 'Sal con fe, maneja con cuidado y regresa con gratitud. ¡Así se hace un buen día de trabajo!'),
];

/// Todos los mensajes mezclados para que no se repita la misma categoría dos días seguidos
/// (gratitud, motivación, bendición, camino, gratitud...), también al dar la vuelta completa.
final List<MensajeDia> mensajesDelDia = _intercalar([_gratitud, _motivacion, _bendicion, _camino]);

List<MensajeDia> _intercalar(List<List<MensajeDia>> listas) {
  final res = <MensajeDia>[];
  final mayor = listas.map((l) => l.length).reduce((a, b) => a > b ? a : b);
  for (var i = 0; i < mayor; i++) {
    for (final l in listas) {
      if (i < l.length) res.add(l[i]);
    }
  }
  return res;
}

/// Mensaje que corresponde a un día (yyyy-MM-dd): el mismo todo el día y distinto cada día.
MensajeDia mensajeParaDia(String dia) {
  final d = LimaTime.parseDia(dia);
  final n = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(2024, 1, 1)).inDays;
  return mensajesDelDia[n % mensajesDelDia.length];
}

/// Saludo según la hora de Lima: "Buenos días", "Buenas tardes" o "Buenas noches".
String saludoSegunHora(int hora) => hora < 12 ? 'Buenos días' : (hora < 19 ? 'Buenas tardes' : 'Buenas noches');
