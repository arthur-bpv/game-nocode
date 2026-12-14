extends "res://scenes/missions/decision_mission.gd"

func _configure() -> void:
	mission_title = "Pilares da segurança"
	concept = "Segurança protege três coisas:\n• Confidencialidade: só quem pode, lê.\n• Integridade: ninguém altera sem permissão.\n• Disponibilidade: funciona quando se precisa."
	summary = "Para lembrar: leu sem poder, confidencialidade. Alterou, integridade. Parou de funcionar, disponibilidade."
	choices = ["Confidencialidade", "Integridade", "Disponibilidade"]
	rounds = [
		["Um invasor leu as senhas dos alunos que passavam pela rede sem criptografia. O que foi quebrado?", 0,
			"Pergunte: os dados foram lidos, mudados ou ficaram inacessíveis?",
			"Alguém sem permissão leu as senhas."],
		["O valor de uma transferência foi mudado no meio do caminho. O que foi quebrado?", 1,
			"Aqui o problema não é quem leu, e sim o que aconteceu com o valor.",
			"O conteúdo foi alterado sem permissão."],
		["Pedidos falsos em excesso tiraram o portal acadêmico do ar. O que foi quebrado?", 2,
			"Os alunos conseguem usar o portal?",
			"O serviço deixou de atender quem precisava dele."],
		["Faltou energia e o único servidor de nomes (DNS) desligou. O que foi quebrado?", 2,
			"Ninguém leu nem mudou nada. O que deixou de acontecer?",
			"O serviço parou. Nem todo incidente é um ataque."],
	]
