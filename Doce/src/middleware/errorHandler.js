export function notFound(req, res) {
  res.status(404).json({ erro: 'Rota nao encontrada' });
}

export function errorHandler(err, req, res, next) {
  console.error('Erro:', err);
  const status = err.status || 500;
  const mensagem = process.env.NODE_ENV === 'production'
    ? 'Erro interno do servidor'
    : err.message;
  res.status(status).json({ erro: mensagem });
}