extends "res://scenes/missions/ordering_mission.gd"

func _configure() -> void:
	scope = &"conectar_wifi"
	mission_title = "Entrando na rede Wi-Fi"
	concept = "Para o notebook usar o Wi-Fi, ele conversa em etapas com o ponto de acesso (o aparelho que emite o sinal). A rede usa senha (WPA2)."
	summary = "Para lembrar: achar, autenticar, associar, criar as chaves e só então receber o endereço IP."
	steps = [
		["Encontrar a rede",
			"O notebook pode entrar numa rede que ainda não conhece?",
			"Ele ouve os anúncios (beacons) ou pergunta quem está por perto."],
		["Autenticação inicial (apresentar-se ao ponto de acesso)",
			"Depois de achar a rede, o primeiro contato é uma apresentação.",
			"No WPA2 esta etapa é aberta. A senha é conferida mais adiante."],
		["Associação (entrar na lista do ponto de acesso)",
			"Antes das chaves, o ponto de acesso precisa aceitar o notebook.",
			"Agora o ponto de acesso sabe que o notebook faz parte da rede."],
		["Criar as chaves de criptografia (4 trocas de mensagens)",
			"A conexão ainda não está protegida. O que falta?",
			"Os dois provam que sabem a senha, sem enviá-la pelo ar."],
		["Receber o endereço IP (DHCP)",
			"O endereço vem quando a ligação já está pronta e protegida.",
			"Com o IP, o notebook já pode usar a rede."],
	]
