# Multiplayer LAN do NETBOT

O cliente Godot abre o provedor de identidade institucional no navegador. O servidor Go recebe o retorno OAuth, emite a sessão do jogo e gerencia salas e a presença dos participantes. O cliente usa os mapas, personagens, missões e progresso do jogo principal. PostgreSQL guarda as contas, sessões e o histórico de participação.

## Multiplayer no jogo principal

O menu **Multiplayer LAN** usa o login institucional e abre os mesmos mapas do modo história. Ao criar uma sala, escolha a disciplina e o assunto no navegador já usado pelo jogo. O anfitrião pode iniciar sozinho; a segunda pessoa entra com o código mesmo após o início. A sala comporta dois jogadores. A saída do convidado não encerra a partida do anfitrião; a saída do anfitrião encerra a sala.

Os dois assuntos atuais de Redes (Protocolos e Endereçamento e Roteamento Estático e Dinâmico) usam suas cenas originais, com tablet, terminais, lista de missões, personalização e conquistas. Posições, apelidos e skins são transmitidos entre os participantes. As atividades e os distintivos continuam individuais, no perfil local existente; resolver uma tarefa no outro computador não concede automaticamente a conquista a todos. O pause é local e mantém a conexão ativa. Uma desconexão reserva o lugar por 30 segundos.

O movimento e as colisões são os do `CharacterBody2D` original. O servidor limita frequência, sequência, velocidade e coordenadas das atualizações, mas não valida as paredes ou as respostas das missões deste modo. Este protocolo não transforma o progresso local em uma classificação competitiva validada no servidor. O protocolo antigo da inspeção simplificada continua aceito para clientes anteriores; o novo cliente abre somente as cenas do jogo principal.

Para distribuir esta integração, atualize cliente e servidor juntos. O servidor aplica a migração `002_story_members.sql` para preservar o histórico quando um convidado sai e outro ocupa a vaga. A interface indica o código durante a partida e permite copiá-lo.

## Implantação no laboratório

1. Reserve o IP do host no DHCP. Defina `LAN_BIND_IP` com esse IP e `PUBLIC_URL` com a origem HTTP, por exemplo `http://192.0.2.10`. Use apenas a rede local aprovada, pois o tráfego HTTP do jogo, inclusive as credenciais de sessão do NETBOT, passa sem criptografia.
2. Cadastre o cliente OAuth com o retorno exato de `PUBLIC_URL` seguido de `/v1/auth/callback`. Confirme se o provedor de identidade aceita esse retorno HTTP por IP e se o aplicativo tem acesso ao endpoint de identidade HTTPS. O jogo usa PKCE S256. Se o provedor exigir HTTPS para o retorno, será necessário usar uma origem HTTPS cadastrada e um proxy TLS.
3. Dentro de `server`, copie `.env.example` para `.env` com permissão 0600 e configure os valores. Gere senhas distintas para a administração do PostgreSQL e para o serviço com `openssl rand -hex 32` e a chave de identidade com `openssl rand -base64 32`. Preserve uma cópia protegida da chave de identidade junto aos procedimentos de recuperação.
4. Permita TCP 80 apenas da sub-rede aprovada. Aplique o filtro também ao tráfego encaminhado pelo Docker. O Compose vincula a porta ao endereço LAN e mantém PostgreSQL em rede privada. O serviço precisa resolver e alcançar os endpoints HTTPS do provedor de identidade.
5. Execute `docker compose config --quiet` e `docker compose up -d --build`. Verifique `GET /healthz` e `GET /readyz` via HTTP na rede local. A prontidão verifica o banco. Exercite o login de teste e confirme que as estações alcançam o host pelo Wi-Fi usado no laboratório.
6. Digite o IP em **Multiplayer LAN**. O cliente assume `http://` na ausência de protocolo. Se houver um proxy TLS externo, informe a URL HTTPS correspondente. Para distribuir um endereço padrão no laboratório, defina `NETBOT_LAN_URL` no ambiente do jogo.

## Operação e restauração

- O serviço aplica migrações na inicialização. Rode uma instância do servidor por banco. O estado em memória de uma sala depende da instância que a criou. Reinicie fora das partidas. O serviço marca partidas em andamento como interrompidas na inicialização e preserva desfechos confirmados. O cliente que manteve o ID da partida pode buscar o desfecho pela mesma conta enquanto a sessão estiver válida.
- A limpeza elimina tentativas após cinco minutos e sessões após oito horas. Revogar uma sessão também fecha sua conexão em jogo. Para trocar o segredo OAuth, atualize a configuração e recrie o serviço correspondente. O HMAC é a chave de vínculo das contas. Antes do piloto, aprove com a instituição um procedimento de migração ou revinculação para eventual substituição dessa chave. Uma troca direta cria novos vínculos de identidade.
- Defina com a instituição contas elegíveis, responsáveis, retenção, exclusão de contas e resultados, e processo de incidente. Inclua esses prazos na política de backup. O banco guarda o vínculo pseudonimizado, apelido e resultado. O proxy vem com logs de requisições desabilitados para evitar que URLs de login apareçam em registros.
- Faça o backup a partir de `server` e restaure em uma instância isolada antes de uma atualização. O banco de restauração deve estar vazio e o usuário deve ter acesso de criação de objetos.

```sh
umask 077
docker compose exec -T db pg_dump -U netbot -d netbot -Fc > netbot.dump
docker compose exec -T db createdb -U postgres -O netbot netbot_restore
docker compose exec -T db pg_restore --exit-on-error -U netbot -d netbot_restore < netbot.dump
docker compose exec -T db psql -U netbot -d netbot_restore -c 'SELECT outcome, count(*) FROM matches GROUP BY outcome'
```

O comando de restauração acima é para um Compose isolado, sem clientes conectados. Compare também as contagens em `users` e `match_players`, valide a recuperação de um apelido de teste e descarte a cópia restaurada conforme a retenção aprovada.

## Verificação

- `tests/lan_world_test.gd` verifica o mapa original, o tablet, a lista de missões, a aparência remota e o início solo. Para o teste de ponta a ponta com duas instâncias do jogo, execute os testes Go em `server` com `NETBOT_GODOT_BIN` apontando para o executável do Godot e `NETBOT_TEST_DATABASE_URL` para um banco descartável. `TestStoryGodotClients` abre o mapa de Roteamento, começa sozinho, admite o convidado depois, transmite movimento e skin, reconecta o convidado e verifica que sua saída mantém o anfitrião jogando. O teste usa sessões de teste; o login institucional real deve ser exercitado separadamente.

- Para a integração automatizada, forneça `NETBOT_TEST_DATABASE_URL` apontando para um PostgreSQL local descartável e rode `go test -race -v ./...` em `server`. O teste cria um schema isolado e um provedor OAuth HTTPS simulado.
- No laboratório, use duas contas distintas na mesma versão. Crie uma sala, escolha um assunto e comece sozinho. Abra a segunda instância e entre pelo código depois do início. Percorra o mesmo mapa com WASD ou setas, confira as skins e os apelidos e abra as missões pelo tablet e pelos terminais originais. Saia com o convidado e confirme que o anfitrião continua. Compare o progresso e os distintivos de cada perfil e confirme o reset local.
- Interrompa a rede de uma estação durante a partida. Verifique retomada e posição antes de 30 segundos. Depois desse prazo, o lugar do convidado é liberado; a ausência do anfitrião encerra a sala. Repita após reiniciar o servidor para verificar o desfecho interrompido. Confirme negação de acesso direto ao PostgreSQL nas estações.
- Para os 30 minutos de medição, sincronize os relógios e inicie ambas as estações com `NETBOT_LAN_MEASURE=1`. Colete os eventos `rtt_ms`. Para medir movimento, use a diferença entre `remote at_ms` e `input at_ms` em estações distintas com os mesmos campos `match`, `role` e `seq`. Use os deltas das contagens cumulativas de execução em `/metrics`, acessível internamente em `netbot:8080`, para estimar o p95 da duração dos ticks. Os limites dos buckets são inclusivos e cada tick conta em um único bucket.
- Registre versão, topologia, duração, perda, p95 de RTT, p95 de movimento remoto e p95 do tick. Compare com 80, 150 e 25 ms, respectivamente. Repita com latência e perda simuladas em ambiente de teste.
