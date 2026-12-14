extends "res://scenes/missions/decision_mission.gd"

func _configure() -> void:
	mission_title = "Guarda do firewall"
	concept = "O firewall é o porteiro da rede. Ele lê as regras de cima para baixo e obedece à primeira que combinar.\n1. PERMITIR qualquer origem → servidor, porta 443 (site seguro)\n2. PERMITIR rede 192.168.50.x → servidor, porta 22 (acesso remoto)\n3. BLOQUEAR todo o resto"
	summary = "Para lembrar: a ordem das regras importa, e o que não foi liberado fica bloqueado."
	choices = ["Permitir", "Bloquear"]
	rounds = [
		["Alguém na internet (203.0.113.7) quer abrir o site do servidor, porta 443. E agora, porteiro?", 0,
			"Leia a regra 1: de quem ela aceita a porta 443?",
			"A regra 1 libera a porta 443 para qualquer origem."],
		["A mesma pessoa da internet (203.0.113.7) tenta o acesso remoto, porta 22.", 1,
			"O endereço dela começa com 192.168.50?",
			"Ela não é da rede 192.168.50.x, então sobra a regra 3."],
		["Um computador da administração (192.168.50.8) tenta o acesso remoto, porta 22.", 0,
			"Compare o começo do endereço com o da regra 2.",
			"Ele é da rede 192.168.50.x, liberada pela regra 2."],
		["O mesmo computador (192.168.50.8) tenta a porta 23 (Telnet).", 1,
			"Alguma regra de PERMITIR fala da porta 23?",
			"Nenhuma regra libera a porta 23, então vale a regra 3."],
	]
