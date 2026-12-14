extends "res://scenes/missions/decision_mission.gd"

func _configure() -> void:
	mission_title = "Diagnóstico de sinal"
	concept = "O Wi-Fi usa duas faixas:\n• 2,4 GHz: vai mais longe e atravessa paredes melhor, mas é mais lenta.\n• 5 GHz: é mais rápida, mas alcança menos.\nCanal cheio atrapalha, e um só aparelho não atende um lugar lotado."
	summary = "Para lembrar: antes de agir, veja se o problema é distância, velocidade, disputa de canal ou excesso de gente."
	choices = ["Usar 2,4 GHz", "Usar 5 GHz", "Trocar de canal", "Adicionar ponto de acesso"]
	rounds = [
		["Um sensor atrás de várias paredes envia poucos dados, e o 5 GHz não chega até ele.", 0,
			"Ele precisa de alcance ou de velocidade?",
			"2,4 GHz atravessa melhor, e o sensor precisa de pouca velocidade."],
		["Um notebook ao lado do aparelho Wi-Fi quer baixar rápido, e o 2,4 GHz está lotado.", 1,
			"Está perto e quer velocidade. Qual faixa oferece isso?",
			"De perto, o 5 GHz é mais rápido e tem mais canais."],
		["Aparelho só de 2,4 GHz: sinal forte, mas lento. O vizinho usa o mesmo canal.", 2,
			"O sinal já é forte. O que ele está dividindo com o vizinho?",
			"Um canal livre acaba com a disputa."],
		["Auditório lotado: o único aparelho Wi-Fi não dá conta e há cantos sem sinal.", 3,
			"Mudar de faixa ou canal aumenta o número de aparelhos atendendo?",
			"Mais um ponto de acesso divide as pessoas e cobre os cantos."],
	]
