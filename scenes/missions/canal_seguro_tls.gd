extends "res://scenes/missions/ordering_mission.gd"

func _configure() -> void:
	scope = &"canal_seguro_tls"
	mission_title = "Abrir um canal HTTPS"
	concept = "O cadeado do navegador vem de uma “apresentação” chamada TLS: os dois lados combinam um segredo e o site prova quem é, antes de trocar dados."
	summary = "Para lembrar: primeiro combinar, depois conferir a identidade, e só então enviar os dados."
	steps = [
		["Seu navegador diz “olá” e mostra o que sabe usar (ClientHello)",
			"Quem começa a conversa é quem quer acessar o site.",
			"O cliente começa e já envia sua parte para criar o segredo."],
		["O servidor responde e escolhe como proteger (ServerHello)",
			"Depois do “olá”, alguém precisa responder e escolher o método.",
			"Com as duas partes, os lados já podem calcular o segredo."],
		["O servidor mostra o certificado, sua “identidade”",
			"Antes de confiar, o navegador precisa saber com quem fala.",
			"O certificado, com uma assinatura, prova que é o site verdadeiro."],
		["O navegador confere o certificado e confirma (Finished)",
			"O certificado foi mostrado. O que o navegador faz com ele?",
			"Só com a identidade conferida o navegador segue."],
		["Os dados do site trafegam cifrados",
			"Os dados só vão depois de tudo conferido.",
			"Agora quem interceptar não consegue ler."],
	]
