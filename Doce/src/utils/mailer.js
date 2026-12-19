import nodemailer from 'nodemailer';

let transporter = null;
let modo = 'nao-iniciado';

async function getTransporter() {
  if (transporter) return transporter;

  // Producao: SMTP real
  if (process.env.SMTP_HOST) {
    transporter = nodemailer.createTransport({
      host: process.env.SMTP_HOST,
      port: Number(process.env.SMTP_PORT) || 587,
      secure: Number(process.env.SMTP_PORT) === 465,
      auth: {
        user: process.env.SMTP_USER,
        pass: process.env.SMTP_PASS
      }
    });
    modo = 'smtp-real';
    console.log('Mailer: SMTP real configurado (' + process.env.SMTP_HOST + ')');
    return transporter;
  }

  // Desenvolvimento: Ethereal (fake inbox)
  try {
    const testAccount = await nodemailer.createTestAccount();
    transporter = nodemailer.createTransport({
      host: 'smtp.ethereal.email',
      port: 587,
      secure: false,
      auth: { user: testAccount.user, pass: testAccount.pass }
    });
    modo = 'ethereal';
    console.log('Mailer: Ethereal (dev) configurado. Emails serao capturados.');
    return transporter;
  } catch (err) {
    console.warn('Mailer: falhou configurar Ethereal. Emails serao logados no console.');
    modo = 'console';
    return null;
  }
}

export async function enviarEmail({ to, subject, html }) {
  try {
    const t = await getTransporter();

    if (!t || modo === 'console') {
      console.log('========================================');
      console.log('[EMAIL SIMULADO - sem transporte]');
      console.log('Para:', to);
      console.log('Assunto:', subject);
      console.log('Conteudo HTML:', html.slice(0, 300) + '...');
      console.log('========================================');
      return { ok: true, modo: 'console' };
    }

    const info = await t.sendMail({
      from: process.env.SMTP_FROM || '"Doce Gula" <noreply@docegula.com>',
      to, subject, html
    });

    const previewUrl = nodemailer.getTestMessageUrl(info);
    if (previewUrl) {
      console.log('========================================');
      console.log('EMAIL ENVIADO - visualizar em:');
      console.log('  Para:', to);
      console.log('  Assunto:', subject);
      console.log('  Abrir:', previewUrl);
      console.log('========================================');
    } else {
      console.log('Email enviado para', to, '- assunto:', subject);
    }
    return { ok: true, previewUrl, modo };
  } catch (err) {
    console.error('Mailer erro:', err.message);
    return { ok: false, erro: err.message };
  }
}

export function templateEmail({ titulo, mensagem, botaoTexto, botaoUrl, rodape }) {
  const cor = '#C9184A';
  return [
    '<!DOCTYPE html><html><body style="margin:0;padding:0;background:#FFF7EF;font-family:Arial,sans-serif">',
    '<div style="max-width:560px;margin:2rem auto;background:#fff;border-radius:16px;overflow:hidden;box-shadow:0 4px 16px rgba(0,0,0,.08)">',
    '<div style="background:' + cor + ';padding:2rem;text-align:center;color:#fff">',
    '<h1 style="margin:0;font-family:Georgia,serif;font-size:2rem">Doce Gula Gourmet</h1>',
    '</div>',
    '<div style="padding:2rem">',
    '<h2 style="margin:0 0 1rem;color:#2E1A16;font-size:1.4rem">' + titulo + '</h2>',
    '<p style="color:#555;line-height:1.6;margin:0 0 1.5rem">' + mensagem + '</p>',
    botaoUrl ? '<div style="text-align:center;margin:2rem 0"><a href="' + botaoUrl + '" style="display:inline-block;background:' + cor + ';color:#fff;padding:.85rem 1.75rem;border-radius:999px;text-decoration:none;font-weight:bold">' + botaoTexto + '</a></div>' : '',
    botaoUrl ? '<p style="color:#999;font-size:.85rem;text-align:center;margin:0">Se o botao nao funcionar, copie este link: <br><a href="' + botaoUrl + '" style="color:' + cor + ';word-break:break-all">' + botaoUrl + '</a></p>' : '',
    '</div>',
    '<div style="background:#FFF7EF;padding:1.5rem;text-align:center;color:#999;font-size:.85rem">',
    '<p style="margin:0">' + (rodape || 'Doce Gula Gourmet \u2014 Irresist\u00edvel do come\u00e7o ao fim') + '</p>',
    '</div>',
    '</div></body></html>'
  ].join('');
}