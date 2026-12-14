extends "res://scenes/missions/decision_mission.gd"

func _configure() -> void:
	mission_title = "Blindar a rede sem fio"
	concept = "Tipos de proteção do Wi-Fi:\n• WEP: o mais antigo, hoje quebrado.\n• WPA2-Personal: uma senha para todos.\n• WPA3-Personal: uma senha, com mais proteção contra adivinhação.\n• Enterprise: cada pessoa tem o próprio login."
	summary = "Para lembrar: use WPA3 quando puder, Enterprise em instituições e nunca WEP."
	choices = ["WEP", "WPA2-Personal", "WPA3-Personal", "WPA2/WPA3-Enterprise"]
	rounds = [
		["Universidade: cada pessoa entra com seu login, que pode ser cancelado. Qual usar?", 3,
			"Qual opção não usa uma senha única para todos?",
			"No Enterprise, um servidor confere o login de cada pessoa."],
		["Casa com aparelhos novos: quer dificultar que adivinhem a senha. Qual usar?", 2,
			"Qual opção com senha única protege melhor contra adivinhação?",
			"O WPA3 impede que se testem senhas em um tráfego gravado."],
		["Uma impressora antiga usa uma senha para todos, mas não entende WPA3. Qual usar?", 1,
			"Ela precisa de senha única, sem ser a opção quebrada.",
			"O WPA2 com criptografia AES é a melhor que ela aceita."],
		["Qual destas NÃO deve mais ser usada?", 0,
			"Procure na lista a que já foi quebrada.",
			"A chave do WEP pode ser descoberta observando o tráfego."],
	]
