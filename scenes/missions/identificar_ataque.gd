extends "res://scenes/missions/decision_mission.gd"

func _configure() -> void:
	mission_title = "Central de incidentes"
	concept = "Quatro ataques comuns:\n• Phishing: isca que engana a pessoa.\n• ARP spoofing: falsifica o “quem é quem” na rede local.\n• DDoS: muitas máquinas sobrecarregam um serviço.\n• Força bruta: testa senhas até acertar."
	summary = "Para lembrar: o sintoma indica o ataque, e cada um pede uma defesa diferente."
	choices = ["Phishing", "ARP spoofing", "DDoS", "Força bruta"]
	rounds = [
		["Um e-mail “urgente” leva a uma página que imita o login da escola. Que ataque é?", 0,
			"Repare em quem está sendo enganado.",
			"A pessoa é enganada e entrega a própria senha."],
		["O log mostra centenas de senhas diferentes testadas na mesma conta. Que ataque é?", 3,
			"Repare no que se repete no log.",
			"O atacante tenta uma senha atrás da outra."],
		["Milhares de máquinas acessam o mesmo servidor ao mesmo tempo, e ele para de responder.", 2,
			"O problema é a quantidade de pedidos vindos de muitos lugares.",
			"Muitas origens esgotam os recursos do servidor."],
		["Na rede local, o endereço do roteador passou a apontar para o computador de um estranho.", 1,
			"Alguém está mentindo sobre quem é quem na rede local.",
			"Respostas ARP falsas desviam o tráfego para o atacante."],
	]
