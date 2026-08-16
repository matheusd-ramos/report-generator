#!/bin/bash
#----------------------------------------
#	Projeto de Shell Scripting
#
#  Aluno: Matheus de Araújo Ramos
#  Professor: Andrei Rimsa Álvares
#  Tema: gerador de relatórios bancários
#----------------------------------------

# ------- REPORT GENERATOR (repgen.sh) -------

# Garante que o script rode sempre a partir da sua própria pasta,
# independente de onde foi chamado
cd "$(dirname "${BASH_SOURCE[0]}")" || { echo "Erro: não foi possível acessar o diretório do script." >&2; exit 1; }

# Verifica se os arquivos de configuração necessários existem
for arquivo in categorias.txt limites.txt; do
	if [[ ! -f "$arquivo" ]]; then
		echo "Erro: arquivo '$arquivo' não encontrado. Ele é necessário para o funcionamento do script." >&2
		exit 1
	fi
done

if [[ ! -d "extratos" ]]; then
	echo "Erro: pasta 'extratos/' não encontrada. Coloque seus extratos do Nubank nela." >&2
	exit 1
fi

if [[ ! -d "categorias" ]]; then
	mkdir -p categorias
fi

# Ano atual, usado para validar datas informadas pelo usuário
ano_atual=$(date +%Y)

# Limpando o arquivo antes de utilizá-lo
> itens_nao_classificados.txt

mes_para_sigla(){
    case "$1" in
        01|1) echo "JAN" ;;
        02|2) echo "FEV" ;;
        03|3) echo "MAR" ;;
        04|4) echo "ABR" ;;
        05|5) echo "MAI" ;;
        06|6) echo "JUN" ;;
        07|7) echo "JUL" ;;
        08|8) echo "AGO" ;;
        09|9) echo "SET" ;;
        10) echo "OUT" ;;
        11) echo "NOV" ;;
        12) echo "DEZ" ;;
        *) echo "ERRO" ;;
    esac
}

intervalo_semana(){
    case "$1" in
        1) echo "1 8" ;;
        2) echo "8 15" ;;
        3) echo "16 23" ;;
        4) echo "24 31" ;;
        *) return 1 ;;
    esac
}

mostrar_ajuda(){
	echo "	 Opção					Descrição"
	echo "-m <mes>/<ano>			Gerar um realório mensal"
	echo "-s <mes>/<ano> <semana>		Gerar um relatório semanal"
	echo "-p <mes>/<ano> <mes>/<ano>	Gerar um relatório no período entre os meses"
	echo "-c <categoria>			Mostrar todas as movimentações da categoria com base no último relatório"
	echo "-l <categoria> <limite>		Definir um limite de gastos para uma categoria"
	echo "-g				Consultar o maior valor (mensal) gasto."
	echo "-h				Mostrar menu de ajuda"
        echo "Usage: $0 [opções] [argumentos]"
	exit 0 
}

classificar(){
	local descricao="$1"
	# Para passar tudo para minúsculas
	local desc_limpa="${descricao,,}"

	# Substituir tudo que não for número ou letra por espaço
	desc_limpa="${desc_limpa//[^[:alnum:]]/ }"

	# Adicionar uma "borda" de espaços para evitar erros
	local desc_norm=" $desc_limpa "

	while IFS=":" read -r categoria palavras; do

	IFS="," read -ra lista <<< "$palavras"

	for p in "${lista[@]}"; do
		if [[ "$desc_norm" == *" $p "* ]]; then
			echo "$categoria"
			return
		fi
	done
	done < categorias.txt

	# Se não achar em nenhuma vai para "outros"
	echo "outros"
}

mostrar_categoria(){
	local categ="$1"
	local arq="categorias/$categ.txt"

	if [[ ! -f "$arq" ]]; then
        	echo "Categoria '$categ' não existe ou não possui movimentações."
        	exit 1
    	fi
	echo "------------------------------------"
	echo "Movimentações da categoria '$categ':"
	echo "------------------------------------"
   	cat "$arq"
	echo "------------------------------------"
}

definir_limite(){
	local categoria="$1"
	local limite="$2"
	local arq="limites.txt"

	case "$categoria" in
		receitas|transferencias|outros)
		echo "Não é possível definir um limite para a categoria '$categoria'"
		exit 1
		;;
	esac

	if [[ ! "$limite" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
		echo "Limite inválido, deve ser um número"
		exit 1
	fi

	# Para remover a linha antiga
	sed -i "/^${categoria}:/d" "$arq"

	echo "${categoria}:${limite}" >> "$arq"

	echo "Limite de '$categoria' definido para R$ $limite."
}

relatorio_mensal(){
	local mes="$1"
	local ano="$2"
	local sigla_mes=$(mes_para_sigla "$mes")

	# Procura o arquivo com a forma correta
	arq=(extratos/NU_*_*${sigla_mes}${ano}*_*.csv)

	if [[ ! -e "${arq[0]}" ]]; then
        	echo "Nenhum arquivo encontrado para ${mes}/${ano}"
        	return 1
    	fi

	# Array para total em cada categoria
	declare -A totais

	# Loop percorre o arquivo categorias.txt e inicializa os totais para cada uma, além de zerar o arquivo de cada categoria
	# OBS: a variável "_" é descartável e o arquivo é passado com redirecionamento
	while IFS=":" read -r categoria _; do
		totais["$categoria"]=0
                > "categorias/$categoria.txt"
	done < categorias.txt

	# Campos "data" e "idendificador" não são usados aqui
	while IFS="," read -r _ valor _ descricao; do

	categ=$(classificar "$descricao")
	echo "[$valor]  $descricao" >> "categorias/$categ.txt"

	# --- BLOCO DE DEBUG ---
    	# Se cair em "outros", salva num log
    	if [[ "$categ" == "outros" ]]; then
        	echo "[$valor] $descricao" >> itens_nao_classificados.txt
    	fi
    	# ----------------------

	totais["$categ"]=$(awk "BEGIN{printf \"%.2f\", ${totais[$categ]:-0} + $valor}")

	done < "$arq"

	echo "-----------------------------------------------------"
	# Mostrar o relatório
	echo "Relatório de $sigla_mes/$ano"
        echo "-----------------------------------------------------"
	while IFS=":" read -r categoria _; do
                # Variável de ambiente para mudar a forma como o sistema interpreta números (C é do Unix, com ponto para decimais)
        	LC_NUMERIC=C printf "%-20s R$ %10.2f\n" "$categoria" "${totais[$categoria]}"
   	done < categorias.txt
        echo "-----------------------------------------------------"

	# Verificar se os gastos na categoria passaram do limite definido
	while IFS=":" read -r categoria _; do
		case "$categoria" in
    			receitas|transferencias|outros)
        			continue ;;
		esac

                limite=$(grep "^${categoria}:" limites.txt | cut -d':' -f2 | tr -d '[:space:]')

		# Sem limite definido para essa categoria, não há o que checar
		[[ -z "$limite" ]] && continue

		total=${totais[$categoria]:-0}
		abs_total=${total#-}
		if awk -v t="$abs_total" -v l="$limite" 'BEGIN { exit !(t > l) }'; then
    			echo "Categoria '$categoria' ultrapassou o limite de $limite! (gastos: $total)"
		fi
        done < categorias.txt
        echo "-----------------------------------------------------"
}

relatorio_semanal(){
	local mes="$1"
	local ano="$2"
        local sigla_mes=$(mes_para_sigla "$mes")
	local semana="$3"

	# Obter o intervalo de dias
	read diaI diaF <<< "$(intervalo_semana "$semana")"

	# Array para total em cada categoria
        declare -A totais
        while IFS=":" read -r categoria _; do
                totais["$categoria"]=0
                > "categorias/$categoria.txt"
        done < categorias.txt

	arq=(extratos/NU_*_*${sigla_mes}${ano}*_*.csv)

	if [[ ! -e "${arq[0]}" ]]; then
                echo "Nenhum arquivo encontrado para ${mes}/${ano}"
                return 1
        fi

	if (( ${#arq[@]} > 1 )); then
		echo "Aviso: mais de um arquivo encontrado para ${mes}/${ano}, usando '${arq[0]}'" >&2
	fi

	while IFS="," read -r data valor _ descricao; do
        	[[ "$data" == "Data" ]] && continue

		# Para transformar 0N em N
		dia=$(sed 's:/.*::; s/^0*//' <<< "$data")

		if (( dia >= diaI && dia <= diaF )); then

                        categ=$(classificar "$descricao")
	                echo "[$valor]  $descricao" >> "categorias/$categ.txt"


			# --- BLOCO DE DEBUG ---
		        # Se cair em "outros", salva num log
        		if [[ "$categ" == "outros" ]]; then
                		echo "[$valor] $descricao" >> itens_nao_classificados.txt
        		fi
        		# ----------------------

	        	totais["$categ"]=$(awk "BEGIN{printf \"%.2f\", ${totais[$categ]:-0} + $valor}")
		fi

	done < "$arq"

        echo "-----------------------------------------------------"
	# Mostrar o relatório
	echo "Relatório da semana $semana de $sigla_mes/$ano"
	echo "-----------------------------------------------------"
        while IFS=":" read -r categoria _; do
		# Variável de ambiente para mudar a forma como o sistema interpreta números (C é do Unix, com ponto para decimais)
               	LC_NUMERIC=C printf "%-20s R$ %10.2f\n" "$categoria" "${totais[$categoria]}"
        done < categorias.txt
        echo "-----------------------------------------------------"

	while IFS=":" read -r categoria _; do
                case "$categoria" in
                        receitas|transferencias|outros)
                                continue ;;
                esac

                limite=$(grep "^${categoria}:" limites.txt | cut -d':' -f2 | tr -d '[:space:]')

                # Sem limite definido para essa categoria, não há o que checar
                [[ -z "$limite" ]] && continue

                total=${totais[$categoria]:-0}
                abs_total=${total#-}
                if awk -v t="$abs_total" -v l="$limite" 'BEGIN { exit !(t > l) }'; then
                        echo "Categoria '$categoria' ultrapassou o limite de $limite! (gastos: $total)"
                fi
        done < categorias.txt
        echo "-----------------------------------------------------"
}

relatorio_periodo(){
	local ini="$1"
	local fim="$2"

	# Para tirar apenas mês e ano
	local mes_ini="${ini%/*}"
	local ano_ini="${ini#*/}"
	local mes_fim="${fim%/*}"
	local ano_fim="${fim#*/}"

	# 10# para transformar em decimal
	if (( 10#$mes_ini < 1 || 10#$mes_ini > 12 || 10#$ano_ini < 1 || 10#$ano_ini > ano_atual || 10#$mes_fim < 1 || 10#$mes_fim > 12 || 10#$ano_fim < 1 || 10#$ano_fim > ano_atual)); then
                echo "Digite um mês ou ano válido."
                exit 1
        fi

	# Remover 0 à esquerda
	mes_ini="${mes_ini#0}"
	mes_fim="${mes_fim#0}"

	if (( ano_ini > ano_fim )); then
        	echo "ERRO: ano inicial maior que ano final." >&2
        	exit 1
	fi

    	if (( ano_ini == ano_fim && mes_ini > mes_fim )); then
        	echo "ERRO: mês inicial maior que mês final no mesmo ano." >&2
        	exit 1
    	fi

	# Arrays de totais
	declare -A totais

	while IFS=":" read -r categoria _; do
                totais["$categoria"]=0
                > "categorias/$categoria.txt"
        done < categorias.txt

	local mes="$mes_ini"
	local ano="$ano_ini"

	# Variável para calcular a média
	local meses_count=0

	# Loop do período
	while true; do

		(( meses_count++ ))

		local sigla_mes=$(mes_para_sigla "$mes")

 		arq=(extratos/NU_*_*${sigla_mes}${ano}*_*.csv)

		if [[ ! -e "${arq[0]}" ]]; then
                	echo "Nenhum arquivo encontrado para ${mes}/${ano}"
                	return 1
        	fi

		if (( ${#arq[@]} > 1 )); then
			echo "Aviso: mais de um arquivo encontrado para ${mes}/${ano}, usando '${arq[0]}'" >&2
		fi

		while IFS="," read -r data valor _ descricao; do
                	[[ "$data" == "Data" ]] && continue

                      	categ=$(classificar "$descricao")
		        echo "[$valor]  $descricao" >> "categorias/$categ.txt"

                        # --- BLOCO DE DEBUG ---
                   	# Se cair em "outros", salva num log
            		if [[ "$categ" == "outros" ]]; then
                       	echo "[$valor] $descricao" >> itens_nao_classificados.txt
           		fi
             		# ----------------------

                       	totais["$categ"]=$(awk "BEGIN{printf \"%.2f\", ${totais[$categ]:-0} + $valor}")

       		done < "$arq"


        	# Parar quando chegar no fim
        	if (( mes == mes_fim && ano == ano_fim )); then
            		break
        	fi

        	# Avançar mês
        	if (( mes == 12 )); then
			mes=1
			(( ano++ ))
		else
        		(( mes++ ))
    		fi
    	done

        echo "-----------------------------------------------------"
	echo "Relatório do período de $ini a $fim"
        echo "-----------------------------------------------------"
	while IFS=":" read -r categoria _; do
                # Variável de ambiente para mudar a forma como o sistema interpreta números (C é do Unix, com ponto para decimais)
                LC_NUMERIC=C printf "%-20s R$ %10.2f\n" "$categoria" "${totais[$categoria]}"
        done < categorias.txt
        echo "-----------------------------------------------------"
	echo "Média mensal por categoria ($meses_count meses)"
        echo "-----------------------------------------------------"
	while IFS=":" read -r categoria _; do
    		total=${totais[$categoria]}

    		media=$(awk -v t="$total" -v m="$meses_count" 'BEGIN { printf "%.2f", t/m }')

    		LC_NUMERIC=C printf "%-20s R$ %8.2f\n" "$categoria" "$media"
	done < categorias.txt
        echo "-----------------------------------------------------"

	while IFS=":" read -r categoria _; do
                case "$categoria" in
                        receitas|transferencias|outros)
                                continue ;;
                esac

                limite=$(grep "^${categoria}:" limites.txt | cut -d':' -f2 | tr -d '[:space:]')

                # Sem limite definido para essa categoria, não há o que checar
                [[ -z "$limite" ]] && continue

                total=${totais[$categoria]:-0}
                abs_total=${total#-}
                if awk -v t="$abs_total" -v l="$limite" 'BEGIN { exit !(t > l) }'; then
                        echo "Categoria '$categoria' ultrapassou o limite de $limite! (gastos: $total)"
                fi
        done < categorias.txt
        echo "-----------------------------------------------------"
}

maior_gasto(){
	declare -A total_mes

	for arq in extratos/*.csv; do

		# Para extrair o campo MMMAAAA
		nome_arq=$(basename "$arq")
		mes_ano=$(echo "$nome_arq" | sed -E 's/.*_([0-9]{2})([A-Z]{3})([0-9]{4})_.*/\2\/\3/')

		soma=0

		while IFS="," read -r _ valor _ _; do
            		[[ -z "$valor" ]] && continue

            		if [[ $valor == -* ]]; then
	                	soma=$(echo "$soma + $valor" | bc -l)
        		fi
        	done < <(tail -n +2 "$arq") # Tail para não pegar cabeçalho

		total_mes["$mes_ano"]=$(awk "BEGIN{printf \"%.2f\", ${total_mes[$mes_ano]:-0} + $soma}")
	done

	maior_gasto=0
	mes=""

	for m in "${!total_mes[@]}"; do
        	valor=${total_mes[$m]}

        	if (( $(echo "$valor < $maior_gasto" | bc -l) )); then
            		maior_gasto=$valor
            		mes=$m
        	fi
   	done

    	echo "Mês com maior gasto: $mes (R$ $maior_gasto)"
	exit 0
}

# Se nenhuma opção for passada, mostra a ajuda
if [[ $# -eq 0 ]]; then
	mostrar_ajuda
fi

while getopts "m:s:p:c:l:gh" opcao; do
	case "$opcao" in

	m)
	mes="${OPTARG%/*}"
	ano="${OPTARG#*/}"

	if (( 10#$mes < 1 || 10#$mes > 12 || 10#$ano < 1 || 10#$ano > ano_atual )); then
		echo "Digite um mês ou ano válido."
		exit 1
	fi

	relatorio_mensal "$mes" "$ano"
	exit 0
	;;

	s)
	mes="${OPTARG%/*}"
        ano="${OPTARG#*/}"

	if (( 10#$mes < 1 || 10#$mes > 12 || 10#$ano < 1 || 10#$ano > ano_atual )); then
                echo "Digite um mês ou ano válido."
                exit 1
        fi

	# A opção -s exige um segundo argumento (a semana), que vem logo
	# depois na linha de comando. getopts não trata argumentos extras
	# de forma nativa, então pegamos manualmente pela posição real
	# (${!OPTIND}) e avançamos o OPTIND para não reprocessá-lo.
	semana="${!OPTIND}"
	if [[ -z "$semana" ]]; then
		echo "Uso: $0 -s <mes>/<ano> <semana>"
		exit 1
	fi
	OPTIND=$((OPTIND + 1))

	if ! intervalo_semana "$semana" > /dev/null; then
		echo "Semana inválida. Use um número de 1 a 4."
		exit 1
	fi

        relatorio_semanal "$mes" "$ano" "$semana"
        exit 0
        ;;

	p)
	# Mesma lógica da opção -s: o segundo mes/ano vem na posição
	# seguinte da linha de comando, não em $2/$3 fixos.
	periodo_fim="${!OPTIND}"
	if [[ -z "$periodo_fim" ]]; then
		echo "Uso: $0 -p <mes>/<ano> <mes>/<ano>"
		exit 1
	fi
	OPTIND=$((OPTIND + 1))

	relatorio_periodo "$OPTARG" "$periodo_fim"
	exit 0
	;;

	c)
	mostrar_categoria "$OPTARG"
	exit 0
	;;

	l)
	limite_valor="${!OPTIND}"
	if [[ -z "$limite_valor" ]]; then
		echo "Uso: $0 -l <categoria> <limite>"
		exit 1
	fi
	OPTIND=$((OPTIND + 1))

	if ! grep -q "^${OPTARG}:" categorias.txt; then
		echo "Categoria '${OPTARG}' não existe em categorias.txt"
		exit 1
	fi

	definir_limite "$OPTARG" "$limite_valor"
	exit 0
	;;

	g)
	maior_gasto
	;;

	h|*)
	mostrar_ajuda
	;;

	esac
done
