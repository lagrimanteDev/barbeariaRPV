# Guia explicativo do sistema de barbearia

Este documento apresenta o objetivo do sistema, a organização do código e o caminho que os dados percorrem. Ele serve como apoio para explicar o trabalho; as instruções de instalação continuam no [README principal](README.md).

## Visão geral

O sistema organiza a operação de uma barbearia: cadastro de clientes, profissionais e serviços; configuração de horários de trabalho; criação e manutenção de agendamentos; e acompanhamento dos atendimentos e valores concluídos.

O operador usa uma interface web. Essa interface conversa com uma API, que valida as regras de negócio e grava os dados no MySQL ou MariaDB.

```mermaid
flowchart LR
  Operador --> Frontend[Interface React]
  Frontend -->|HTTP e x-empresa-id| API[API NestJS]
  API --> Prisma[Prisma ORM]
  Prisma --> Banco[(MySQL ou MariaDB)]
  Frontend -->|reservas pendentes| LocalStorage[Armazenamento do navegador]
```

## Tecnologias e responsabilidades

| Parte        | Tecnologia               | Responsabilidade                                               |
| ------------ | ------------------------ | -------------------------------------------------------------- |
| Interface    | React, TypeScript e Vite | Apresentar as telas, coletar dados e atualizar a visualização. |
| API          | NestJS                   | Expor rotas HTTP e aplicar as regras de negócio.               |
| Persistência | Prisma e MySQL/MariaDB   | Consultar e alterar os registros do sistema.                   |
| Validação    | DTOs do NestJS           | Validar os dados recebidos nas rotas.                          |
| Testes       | Vitest                   | Verificar regras de serviço e contratos da API.                |

## Organização do código

| Caminho                                       | O que contém                                                                      |
| --------------------------------------------- | --------------------------------------------------------------------------------- |
| `frontend/src/App.tsx`                        | Seleção da empresa, navegação, painel, agenda e coordenação das ações do usuário. |
| `frontend/src/api.ts`                         | Tipos do front-end e funções que fazem requisições HTTP à API.                    |
| `frontend/src/components/BookingWizard.tsx`   | Fluxo de reserva em quatro etapas.                                                |
| `frontend/src/components/AppointmentList.tsx` | Lista de atendimentos e ações de status, remarcação e exclusão.                   |
| `frontend/src/components/ManagementPages.tsx` | Telas de clientes, equipe, expediente e serviços.                                 |
| `src/*/*.controller.ts`                       | Recebem requisições e encaminham os dados para os serviços.                       |
| `src/*/*.service.ts`                          | Implementam as regras de negócio e acessam o Prisma.                              |
| `src/*/dto/`                                  | Definem e validam os dados de entrada da API.                                     |
| `prisma/schema.prisma`                        | Define entidades, campos, relações e enums do banco.                              |
| `prisma/migrations/`                          | Registra as alterações versionadas do esquema do banco.                           |
| `prisma/seed.js`                              | Insere dados fictícios repetíveis para demonstração.                              |

## Modelo de dados

- **Empresa** agrupa os dados de uma barbearia. As operações de negócio recebem o identificador da empresa no header `x-empresa-id`.
- **Cliente**, **Profissional** e **Serviço** pertencem ao contexto da empresa.
- **Agendamento** relaciona cliente, profissional, horário e status.
- **AgendamentoServico** liga um agendamento a um ou mais serviços. Guarda o preço e a duração cobrados naquele atendimento, para que uma edição futura do catálogo não altere o histórico.
- **HorarioSemanal** define os períodos de trabalho recorrentes de cada profissional.
- **ExcecaoAgenda** e **ExcecaoHorarioIntervalo** representam dias fechados ou horários especiais.

Uma reserva pode conter vários serviços. A duração total do atendimento é a soma das durações escolhidas; o valor exibido é a soma dos preços registrados para aquela reserva.

## Como uma reserva acontece

1. O operador seleciona uma empresa. A interface passa seu ID no header `x-empresa-id` nas chamadas de negócio.
2. No assistente de reserva, seleciona um cliente ou cadastra um novo.
3. Escolhe um profissional e um ou mais serviços.
4. Escolhe a data. A interface consulta a API para receber os horários livres e apresenta os horários retornados.
5. Revisa os detalhes e confirma a reserva.
6. A API valida novamente os dados e a disponibilidade antes de gravar o agendamento. Só depois de receber a confirmação da API a interface apresenta a reserva como confirmada.

O front-end mostra horários em incrementos de 15 minutos. A API confere expediente, duração dos serviços, conflitos com outras reservas e se o horário ainda está no futuro. As datas e horas da agenda usam o fuso `America/Sao_Paulo`.

## Disponibilidade e consistência

A consulta de horários livres é uma indicação do que está disponível naquele momento. Outra pessoa pode reservar o mesmo horário antes da confirmação. Por isso, a API repete as validações no momento de gravar e serializa as operações relevantes por profissional. Se o horário deixou de estar disponível, a API rejeita a reserva e a interface pede que o operador escolha outro.

Cada tentativa de criação precisa de um header `Idempotency-Key`. Se a mesma chave for repetida com o mesmo conteúdo, a API devolve a reserva criada anteriormente. Se a chave for reutilizada com dados diferentes, a operação é rejeitada. Isso evita duplicar uma reserva quando a conexão falha e o cliente tenta novamente.

## Modo offline

Quando o navegador perde conexão durante a criação de uma reserva, o front-end pode guardar a tentativa em `localStorage` e tentar enviá-la novamente. As tentativas automáticas duram até dois minutos; depois disso, a fila exige uma ação manual. Uma reserva nessa fila ainda não está confirmada: ela só passa a ser válida quando a API responde com sucesso.

## Expediente e agenda

Cada profissional pode ter vários períodos por dia da semana. Também é possível cadastrar uma exceção para uma data específica, fechando o dia ou substituindo os horários habituais.

Alterações de expediente são rejeitadas quando deixariam agendamentos futuros fora dos horários de trabalho. O operador precisa resolver essas reservas antes de salvar a mudança.

Na agenda, o operador pode filtrar por data e status, remarcar um atendimento, cancelar, registrar falta, concluir ou excluir. Para remarcar, a API verifica novamente o profissional, o expediente e a sobreposição com outras reservas.

## Status e painel diário

Os status possíveis são:

| Status      | Significado                                                            |
| ----------- | ---------------------------------------------------------------------- |
| `AGENDADO`  | Reserva confirmada e ainda não finalizada.                             |
| `CONCLUIDO` | Atendimento realizado.                                                 |
| `CANCELADO` | Atendimento cancelado.                                                 |
| `FALTOU`    | Cliente não compareceu; só pode ser registrado depois do fim previsto. |

Ao concluir um atendimento, a API grava o momento da conclusão em `concluidoEm`. O painel soma o valor dos serviços concluídos naquele dia, usando o fuso de São Paulo. A interface recalcula o dia corrente periodicamente, para que os indicadores diários mudem após a meia-noite sem exigir que a página seja recarregada.

Na tela **Agendamentos**, o botão **Concluir todos do dia** envia a conclusão dos atendimentos ainda `AGENDADO` na data selecionada. Cada atendimento é atualizado individualmente; se parte das requisições falhar, o painel informa o resultado parcial e permite tentar novamente os restantes.

Para registros que já estavam concluídos antes da criação de `concluidoEm`, a migração usa a data marcada do atendimento como aproximação. O horário real de conclusão não existia no histórico anterior.

## Rotas principais

As rotas de negócio recebem `x-empresa-id`. Entre as rotas principais estão:

| Método e rota                                      | Uso                                                               |
| -------------------------------------------------- | ----------------------------------------------------------------- |
| `GET /empresas?ativas=true`                        | Lista as empresas ativas para seleção.                            |
| `GET /agendamentos/horarios-disponiveis`           | Consulta horários para um profissional, data e lista de serviços. |
| `POST /agendamentos`                               | Cria uma reserva; exige `Idempotency-Key`.                        |
| `PATCH /agendamentos/:id/status`                   | Atualiza o status do atendimento.                                 |
| `PATCH /agendamentos/:id/remarcar`                 | Remarca um atendimento.                                           |
| `GET /profissionais/:id/expediente`                | Consulta horários semanais e exceções.                            |
| `PUT /profissionais/:id/expediente/semanal`        | Atualiza o expediente semanal.                                    |
| `PUT /profissionais/:id/expediente/excecoes/:data` | Cria ou altera uma exceção de data.                               |

As demais rotas de cadastro estão nos controllers de clientes, profissionais, serviços e empresas. Exemplos de requisições estão em [routes.http](routes.http).

## Segurança e limites

O header `x-empresa-id` apenas escolhe a empresa cujos dados serão consultados. Ele não identifica um usuário e não substitui autenticação nem autorização. O projeto está preparado para demonstração e uso interno privado; antes de publicá-lo na internet, é necessário implementar controle de acesso na API.

## Roteiro curto para apresentação

> Este projeto é um sistema de gestão para barbearias. A interface React permite cadastrar clientes, profissionais e serviços, configurar os horários da equipe e criar reservas. A API NestJS valida cada operação e persiste os dados com Prisma em um banco MySQL ou MariaDB. Na criação do agendamento, o sistema calcula a duração, verifica o expediente e evita conflitos; também usa uma chave idempotente para não duplicar reservas em caso de falha de conexão. O painel organiza os atendimentos do dia e soma os valores pela data real de conclusão. A aplicação também oferece uma fila offline para tentativas de reserva, deixando claro que uma tentativa só está confirmada após a resposta da API.

## Executar o projeto

Os requisitos, variáveis de ambiente, instalação, migrações, carga de demonstração e comandos para iniciar a API e o front-end estão no [README principal](README.md).
