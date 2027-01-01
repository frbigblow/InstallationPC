<#
  InstallationPC.ps1 - Preparation des PC par phases, avec reprise apres redemarrage et changement de session.

  # --- Properties ---
  Title       : InstallationPC
  Description : Preparation des PC par phases, avec reprise.
  Version     : 1.25.0					# File and product version (1 to 4 numbers)
  Product     :							# Product name (empty = Title)
  Author      :	frbigblow				# fills Company and Copyright when they are empty
  Company     :							# Publisher / company
  Copyright   :							# empty = (c) year + Author
  Trademark   :							# Legal trademarks
  Repository  : https://github.com/frbigblow/InstallationPC

  # --- Files (paths relative to the script folder) ---
  Icon        :	docs\img\InstallationPC.ico	# .ico (empty = MyScript.ico if present)
  Output      :							# exe name or path (empty = MyScript.exe)
  EmbedFiles  :							# target=source ; target=source  (extracted at startup)

  # --- Options yes / no (empty = no) ---
  NoConsole       :	yes						# no console window (GUI scripts)
  ConHost         :							# force conhost instead of Windows Terminal
  RequireAdmin    :							# laisser vide : le script demande lui-meme les droits
  DPIAware        :							# sharp display with Windows scaling
  LongPaths       :							# paths longer than 260 characters
  SupportOS       :							# declare support for recent Windows versions
  Virtualize      :							# registry/file virtualization (not with RequireAdmin)
  NoOutput        :							# no standard output
  NoError         :							# no error output
  NoVisualStyles  :							# classic Windows style (with NoConsole)
  ExitOnCancel    :							# exit when Cancel is clicked on an input prompt
  ConfigFile      :							# generate an .exe.config file
  UnicodeEncoding :							# Unicode console output
  CredentialGUI   :							# Get-Credential as a window (console mode)
  PrepareDebug    :							# data needed to debug the exe

  # --- Misc ---
  Arch        :							# x64, x86 or empty (automatic)
  Thread      : STA						# STA (default, required by WinForms) or MTA
  LCID        :							# exe language, e.g. 1033 = English, 1036 = French
 
  # --- Description ---
  Construit sur BigBlow_PoshTemplate (partie FRAMEWORK : voir les ecarts dans docs\DOCUMENTATION.md).
  Lance les scripts de InstallationPCData\scripts\phase1 a phase4. Voir docs\DOCUMENTATION.md.
#>

# param() must be the first statement of a PowerShell script, so it sits above the EDIT ME zone.
param(
    [switch]$Relaunched,
    [switch]$Updated,
    [switch]$Utilisateur,       # mode utilisateur : etapes de scripts\utilisateur, sans droits administrateur (voir la fin du fichier)
    [switch]$PremiereSession,   # avec -Utilisateur : ouvert par Windows a la premiere session, en pas a pas
    [switch]$SansMiseAJour,     # avec -Utilisateur : relance juste apres une mise a jour
    [switch]$MiseAJour,         # tache planifiee en compte systeme : met a jour le programme, sans fenetre (voir la fin du fichier)
    [switch]$Silencieux         # deploiement par GPO sur un PC deja configure : installe ou repare, sans fenetre (voir la fin du fichier)
)

# Windows bride PowerShell sur certains PC (controle intelligent des applications, AppLocker...) : rien ne pourrait s'ouvrir, le dire
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
    Write-Host "Windows limite PowerShell sur ce PC ($($ExecutionContext.SessionState.LanguageMode)) : InstallationPC ne peut pas s'ouvrir." -ForegroundColor Red
    Write-Host 'A verifier : Securite Windows, Controle des applications et du navigateur, Controle intelligent des applications.'
    if (-not $Relaunched) { $null = Read-Host 'Entree pour fermer' }
    exit 1
}

# Le compte systeme compile et ecrit ici, et non dans C:\Windows\Temp ou tout utilisateur peut creer des fichiers
if ($MiseAJour) {
    $env:TEMP = $env:TMP = Join-Path $PSScriptRoot 'InstallationPCData\temp'
    try { [void][System.IO.Directory]::CreateDirectory($env:TEMP) } catch { exit 1 }   # lance sans les droits
}

# Lance par la GPO depuis C:\Windows : meme precaution, mais pas a cote du fichier lance
if ($Silencieux) {
    $env:TEMP = $env:TMP = Join-Path $env:SystemRoot 'InstallationPC-temp'
    try { [void][System.IO.Directory]::CreateDirectory($env:TEMP) } catch { exit 1 }   # lance sans les droits
}

# ######################################################################
#                               EDIT ME
# ######################################################################

# Identity (keep $Version in sync with the GitHub release tags)
$AppName     = 'InstallationPC'           # program file name, window titles, release asset name
$Version     = '1.25.0'                   # x.y.z
$Author      = 'frbigblow'
$GithubOwner = 'frbigblow'
$GithubRepo  = 'InstallationPC'
$GithubBranch = 'main'                    # branch holding InstallationPCData\lang and \themes
# Adresses du depot. Sur Forgejo : https://SERVEUR/$GithubOwner/$GithubRepo, .../api/v1/repos/$GithubOwner/$GithubRepo et $RepoUrl/raw/branch/$GithubBranch
$RepoUrl     = "https://github.com/$GithubOwner/$GithubRepo"
$ApiUrl      = "https://api.github.com/repos/$GithubOwner/$GithubRepo"
$RawUrl      = "https://raw.githubusercontent.com/$GithubOwner/$GithubRepo/$GithubBranch"

# Files and Windows integration
$DataFolderName = "${AppName}Data"        # data subfolder next to the program
$RunValueName   = $AppName                # value name in HKCU\...\Run
$StartMenuName  = $AppName                # Start menu shortcut name (without .lnk)
$DesktopName    = $AppName                # desktop shortcut name (without .lnk)
$InstallFolder  = 'C:\sources\InstallationPC'   # dossier d'installation par defaut
$CleRegistre    = 'SOFTWARE\InstallationPC'     # dans HKLM : dossier choisi sur ce poste
$DossierTaches  = '\InstallationPC'                # dossier du Planificateur de taches
$NomTache       = 'Reprise de la preparation'      # ouvre le programme a l'ouverture de session, jusqu'a la fin
$NomTacheMaj    = 'Mise a jour du programme'       # lancee par "Configurer mon poste", en compte systeme
$NomLienUtilisateur = 'Configurer mon poste.lnk'   # mode utilisateur ; meme nom dans scripts\phase4\045-mode-utilisateur.ps1
$UrlDepot       = "$RepoUrl/archive/refs/heads/$GithubBranch.zip"   # archive du depot qui contient InstallationPCData, scripts compris

# Defaults
$DefaultLang  = 'fr'                      # '' = detect from the Windows UI language, or 'en', 'fr'...
$DefaultTheme = 'dark'                    # file name (without .json) in the themes folder
# Add a new setting here: it is loaded, type-checked and saved automatically.
$DefaultOptions = [ordered]@{
    StartMenuShortcut = $true      # menu Demarrer de toutes les sessions
    MinToTray         = $true
    CheckUpdates      = $true
    RepriseAuto        = $true      # reprendre a l'ouverture de session
    RedemarrageAuto    = $true      # compte a rebours avant redemarrage
    DelaiRedemarrage   = 60         # secondes
    PopupAvertissement = $true
    ModeAuto           = $true      # avertissements simples et fenetres terminees : continuer seul
    DelaiAuto          = 30         # secondes avant de continuer seul
    JournalDetaille    = $true      # afficher les lignes DEBUG
    EssaisMax          = 5          # essais d'une etape avant blocage
    Sonnerie           = $true      # bouton de la fenetre principale
    VolumeSonnerie     = -1         # curseur, 0 a 100 ; -1 = pas encore touche : reglages.json, rubrique Sonnerie
    SonnerieFichier    = 'Ring06.wav'   # dans C:\Windows\Media
    EcranVerrouillage  = ''         # image de l'ecran de verrouillage ; '' = reglages.json, '-' = aucun
    VersionReglages    = 3          # voir Update-Reglages
}

# ======================================================================
#  ICONS - BASE64
#   - App icon : shortcuts (desktop / Start menu), window and taskbar
#   - Tray icon: notification area
# ======================================================================
# Fichiers sources dans docs\img du depot : InstallationPC.ico et InstallationPC-notification.ico
$AppIconBase64 = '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G//dfxv/3X8b/91/G//dfxv/3X8b/8p0Gv8fLTP/ILD//yCw//8gsP//ISYn/9J5Gv/dfxv/6L+U/+/l3P/v5dz/6L+U/91/G//egyL/3X8b/91/G//dfxv/67V8//vv4v/77+L/++/i/0A4M/8goOb/ILD//yCw//8fS2L/pGAY/91/G//ov5T/7+Xc/+/l3P/ov5T/7r6M//79+//qr3D/3X8b/91/G//uv43/////////////////c2BN/yB6q/8gsP//ILD//yBxnv91RhX/3X8b/+i/lP/v5dz/7+Xc/+i/lP/uwI7////////9/P/pq2n/3X8b/+GNNP/ln1T/5Z9U/+WfVP+cYCL/H1Nv/yCw//8gsP//IJjZ/0YrEv/dfxv/6L+U/+/l3P/v5dz/6L+U/92AHf/z0q7///////79+//op2L/3X8b/91/G//dfxv/3X8b/8l0Gv8fLTT/ILD//yCw//8gsP7/ISYn/8ZzGv/ov5T/7+Xc/+/l3P/ov5T/3X8b/96BH//01rX///////77+f/lnlL/3X8b/91/G//dfxv/3X8b/zslEv8goOf/ILD//yCw//8fcJz/KCUg/6qUfv/v5dz/7+Xc/+i/lP/dfxv/3X8b/+aiWf///////////+69iv/dfxv/3X8b/91/G//DcBn/JScl/yCh6P8gsP//ILD//yCw//8gnOH/JSss/8/Fvf/v5dz/6L+U/91/G//lnE7//fn0///////23cP/3oMi/91/G//dfxv/3X8b/3dHFf8gbJb/ILD//yCw//8gsP//ILD//yCw//8gb5r/e3Fq/+/l3P/ov5T/5JhH//338f//////9+HK/96FJf/dfxv/3X8b/91/G//dfxv/WDUT/yCNyP8gsP//IKnz/x9Vcf8gfK//ILD//yCQzv9ZT0j/7+Xc/+i/lP/z0q7///////jkz//fhij/3X8b/91/G//dfxv/3X8b/91/G/9nPhT/IH2w/yCw//8fZ43/WjYT/yUiHv8grvz/IIG2/2hfWP/v5dz/6L+U/+OVQv/uwZD/34gr/91/G//dfxv/3X8b/91/G//dfxv/3X8b/6dhGP8fOUf/IK77/yCGvv9bNxP/TzET/yCPy/8fPk3/raSc/+/l3P/owJb/3X8b/91/G//dfxv/3X8b/91/G//dfxv/3X8b/91/G//dfxv/3X8b/2k/FP8fQlT/II3I/y0gFf+BTBb/Hycq/2leVv/u5Nv/7uXb2O7h1P/owJb/6L+U/+i/lP/ov5T/6L+U/+i/lP/ov5T/6L+U/+i/lP/ov5T/576U/52Ogf9MQzz/WU9H/+K7k/+3pZP/7eDT/+7l29jx49k37+Xc2O/l3P/v5dz/7+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dzY8ePZN+AAcADgAHAA4ABwAIAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKAAAABgAAAAwAAAAAQAgAAAAAABgCQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD27edW9+/o+/fv6P/37+j/9+/o//fv6P/37+j/9+/o//fv6P/37+j/9+/o//fv6P/37+j/9+/o//bu5/z27edWAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD37+eA9+/o//fv6P/37+j/9+/o//fv6P/37+j/9+/o//fv6P/37+j/7+fg/9nRyv/z6+T/9+/o//fv6P/37+eAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD27edW9u7n/Pfv6P/37+j/9+/o//fv6P/37+j/9+/o//fv6P+dlY7/KSAa/x8aFv8xKCL/s6qk//bu5/z27edWAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAMiyn//Isp//yLKf/6GOfv8gHx3/IIzH/yCw/v8gfbD/HhcT+CIZER4AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAADw5twz7uPbeu/l24Dv5duA7+XbgO/l24Dv5duA7+XbgNzMvv/czL7/3My+/3dqYf8fVHD/ILD//yCw//8gsP//H0JU/2thWq/v5duA7+XbgO7j23rw5twzAAAAAO7j217u5Nv97+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dz/7+Xc/4uBev8fS2P/ILD//yCw//8gsP//IGmR/2FXUP/v5dz/7+Xc/+/l3P/u5Nv97uPbXu/l3OLv5dz/6LuN/+Wtcv/lrXL/5a1y/+Wtcv/lrXL/5a1y/+Wtcv/lrXL/5a1y/7SFVP8fJij/ILD//yCw//8gsP//IJDN/y4kHf/krHL/5a1y/+i7jf/v5dz/7+Xc4u/l3P/u4dT/3X8b/91/G//dfxv/3X8b/91/G//dfxv/3X8b/91/G//dfxv/3X8b/9h8G/8lGhD/IJnb/yCw//8gsP//IK78/x8eHf+6bBn/3X8b/91/G//u4dT/7+Xc/+/l3P/u4NL/3X8b/91/G//dfxv/3X8b/91/G//dfxv/3X8b/+y2ff/suYL/7LmC/+y5gv9UQzT/IHOg/yCw//8gsP//ILD//x9CVf+LUhb/3X8b/91/G//u4NL/7+Xc/+/l3P/u4NL/3X8b/+emYP/prGv/3X8b/91/G//dfxv/3X8b//////////////////////+Ph4H/H0xk/yCw//8gsP//ILD//yBpkf9cNxT/3X8b/91/G//u4NL/7+Xc/+/l3P/u4NL/4pM+////////////78OU/91/G//dfxv/3X8b///+/v////////////////+/pYn/HyYp/yCw//8gsP//ILD//yCPzP8tHhH/3H4b/91/G//u4NL/7+Xc/+/l3P/u4NL/34cq//zy6P///////////+6+i//dfxv/3X8b/+CKLv/gjDL/4Iwy/+CMMv/ZgCP/JRkQ/yCZ3P8gsP//ILD//yCu+/8fHhz/u2wZ/91/G//u4NL/7+Xc/+/l3P/u4NL/3X8b/+OUQf/89Oz////////////suYL/3X8b/91/G//dfxv/3X8b/91/G//dfxv/TzAT/yBzoP8gsP//ILD//yCw//8fQlT/iVEW/91/G//u4NL/7+Xc/+/l3P/u4NL/3X8b/91/G//jl0b//fbw//////////7/67R5/91/G//dfxv/3X8b/91/G//dfxv/fksW/x9NZf8gsP//ILD//yCw//8gcp//IhoU/3NEFf/r3dD/7+Xc/+/l3P/u4NL/3X8b/91/G//dfxv/5Z9T/////////////v37/96EJP/dfxv/3X8b/91/G//dfxv/hk8W/x8xOv8gsP//ILD//yCw//8gsP//IJnb/x8xO/9xZ2D/7+Xc/+/l3P/u4NL/3X8b/91/G//egiH/9dq9////////////9t7F/91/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AP8WZJH/Ir3//yCs+f8gtf//H5zi/yIbFf+5ZBP/1HMW/89yGf/MZgX/5LKD/v////+mkX/appF/2v/////mtYb+zGMA//bl0////////////+7Mq//RcBL/z2wL/9ySSv///v3////////////////////////////82rf/iEAA/xM1Sv8jt///IK/9/yCv/f8jt///EzNH/4tHCf/eexv/0HQb/85qB//mtIT+/////6aRf9qmkYDa/////+e2h/7QaQb/3I9D//vy6v////////////HTtf/UdRf/0nAP/92SSP/iomL/4qFi/+KiYv/iomL/4J5d/9t/I/+8ZxT/IhwW/x+d4/8gtf//IKz5/yO9//8VYY3/VigC/95+Hv/Tdx3/0W0K/+e1hf7/////ppGA2qaRgNr/////6LeG/tRyD//VdBP/3Iw8//rw5f////////////TZv//Xex7/1HEN/9RyEP/UcQ7/1HEO/9RxD//UcQ//1Xga/9x/If9IIgL/F2+h/yK8/v8grPn/Ibf//x2R0/8rGg3/yXIc/9h8IP/TcAz/6LeG/v////+mkYDappGA2v/////puYf+1nMP/9uBJv/XdhP/3Ys2//rt4f////////////bfyP/bgij/2X0f/9p/I//afyL/2n8i/9p+Iv/Wex//54Yj/39CCf8SPln/I7r//yCu/P8gsP7/IrL8/xQpNv+iWxX/8I0o/9JxD//puIf+/////6aRgNqmkYDa/////+u6if7ZdxL/3IEk/9yCJf/aexr/3ocu//jl0f/+/fv///////TXuf/aehb/3IEj/9yAIf/cgCH/3IAh/9p/If/khSP/tmgZ/xoeIP8hp/H/ILP//yCt+v8hvP//G1h5/zkPAP+jYh//4n4U/+q6iP7/////ppGA2qaRgNr/////7LyK/tx6FP/ehSb/34Un/91/HP/gijD/+OXR//79+///////9di5/9x9Gf/ehCb/3oMk/96DJP/egyT/3oMj/96DJP/ghif/QyIH/xh3rP8iuv//IK37/yCy/v8hp+v/GmeO/xEZIf9xOAX/9MOP/v7+/v+mkYDappGA2v/////tvYv+3n4W/+GKLf/fgBv/5JM9//vv4v////////////jiyv/hii3/4IQj/+GHJ//hhib/4YYm/+GGJv/ghib/4ocm/9uFKf87GwL/GWua/yK7//8grvz/IK///yCx//8iv///JKDf/wsSGv+ZhHL+/////6KOf9qmkYDa/////+6/jP7hghz/4oQg/+eaR//88uf////////////33sP/44kp/+KGI//jiir/44ko/+OJKf/jiSn/44ko/+CHKP/xkyz/kFIU/w8sPv8jtfz/ILD+/yCv/v8gsP//IK78/yCp9v8iv///G32y/zEjG/708e3/qZaH2qaRgNr/////8MGP/uOBFv/qoVH//fXs////////////99q7/+WKJ//liif/5o4t/+aMK//mjSv/5o0r/+aNK//ljCv/44sr//CVMP9YLQb/FGaV/yO+//8grfr/ILP//yGz//8it///ILb//yCv/f8isf3/FB8k/se8tP+1o5XappGA2v/////xw5H+5YMV//vq1/////////////fXs//njCb/6I4r/+iRMP/okC3/6JAt/+iQLf/okC3/6JAt/+iPLf/njy3/7JQx/0cmCP8Xe7P/Irn+/yCv/P8hrPL/GT5T/xUuQP8hh7z/ILX+/yO3//8QLDv+saKZ/7iomtqmkoDa//////LFkv7ohhj/9cub//748v/20ab/6Y4m/+qSL//rlDL/65Mw/+uTMP/rkzD/65Mw/+uTMP/rkzD/6pIv/+mRL//0mzX/VS0I/xVrnP8iuf7/Irn//xZZgP9RJgH/dj0I/xUyRf8iuP//I7L//xMiKv7Bta3/tqaW2qaSgNr/////88aS/uyOI//tlTD/755D/+ySK//tljH/7Zc0/+2WMv/tljL/7ZYy/+2WMv/tljL/7ZYy/+2WMv/tljL/6pQy//yhN/+NUxb/DzJI/yW6//8iufz/FG+k/1QvDf/ZjDP/HxoW/yGr+P8ekM7/KRwV/u7q5v+rmYrapZKB2f/////0xpH+75Mp//CcO//vmDP/8Js4//CaOP/wmjf/8Jo3//CaN//wmjf/8Jo3//CaN//wmjf/8Jo3//CaN//umTb/85w3/+SUN/8wGgn/F2WT/ybH//8hqvP/Gxwc/9GGMP9PLg//F2uc/wwrPf+GcGD+/////6OPgNmmkoHb//////bMnP7xkB7/8pkw//KYLv/ymC7/8pgt//KYLf/ymC3/8pgt//KYLf/ymC3/8pgt//KYLf/ymC3/8pgt//KYLf/vli3//J4w/8J6Jf8kDgD/EERh/yGe1v8MM0z/m1gR/6VpIv8FAQL/YDEA//bPoP79/v//ppKB25yHdsj/+vb9+/Lo/PS9fP/0smT/9bRo//W0Z//1tGf/9bRn//W0Z//1tGf/9bRn//W0Z//1tGf/9bRn//W0Z//1tGf/9bRn//W0Z//ysmb//7tp/9aiY/9iSjj/KiEc/xIUFv+dd03//b1s/8iWW//0vn3///Po/P/59v2ch3XIeF9IW9PDt////////////f////3////9/////f////3////9/////f////3////9/////f////3////9/////f////3////9/////f////3////9/////f////3u6uf94NnV/f////3////9/////f////3/////08O3/3hfSFsAAAAAhGtXd72snfHZzML/287E/9vOxP/bzsT/287E/9vOxP/bzsT/287E/9vOxP/bzsT/287E/9vOxP/bzsT/287E/9vOxP/bzsT/287E/9vOxP/ZzcP/2c3E/+DUy//j187/28/F/9vOw//ZzcT/2czB/72snfGCa1d3AAAAAP///wEAAAAATS4PIXdYQlF2W0dWdlhEVnZbRFZ2W0RWdltEVnZbRFZ2W0RWdltEVnZbRFZ2W0RWdltEVnZbRFZ2W0RWdltEVnZbRFZ2W0RWdltEVnZbRFZ2W0RWc1VBVnBVPlZ2WERWdltEVnZbR1Z3WEJRTS4PIQAAAAD///8B/QAAv/oAAF/6AABf+gAAX8EAAIN/8A/+wAAAAwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAAUAAAAIoAAAAKAAAAFAAAAABACAAAAAAAEAaAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAAEYqHBJmRCctYD4nLV48Ji5eQiYuXkImLl5CJi5eQiYuXkImLl5CJi5eQiYuXkImLl5CJi5eQiYuXkImLl5CJi5ePCYuYD4nLWZELS1QNRoTAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAB/f38CAAAAAH1kTlGii3vktaKT+bCekPuxno/8sZ6P/LGej/yxno/8sZ6P/LGej/yxno/8sZ6P/LGej/yxno/8sZ6P/LGej/yxno/8sZ6P/LCekPu1opP5oot65X9mT1AAAAAAf39/AgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAATgcAAmZg3Ll+/Ho///38f799u///vbw//728P/+9vD//vbw//728P/+9vD//vbw//728P/+9vD//vbw//728P/+9vD//vbw//728P/99u////fx/vvw6P+Zg3HlOBwACQAAAAEAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/wAAAQAAAAA2EgAOn4p68f/68/z/+fP5/ffx+//38fv/9/H7//fx+//28P7+9/D//vfw//738P/+9/D//vfw//738P//9vD+//fx+//38fv/9/H7/ffx+//58/n/+vP8nop58TYSAA4AAAAA/wAAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABVVVUDAAAAAINpV4C7p5f/2Mi8/9XFuP/Wxrn/1sa5/9TFuP/Juq7/yLqu/8i6rv/Iuq7/yLqu/8i6rv/Iuq7/ybqu/9TFuP/Wxrn/1sa5/9XFuP/YyLz/u6eX/4NpVYAAAAAAVVVVAwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAQAAAAEAAAAB//8AAX9/fwIAAAAAcVZCQXpeSWR3W0dkeFxIZnZdRmWBZ1R2p497+qmSff+okHz+qJB8/6iQfP+okHz+qZJ9/6ePe/qAZlF3dFlFZ3RbR2d3W0dkel5JZHFWQkEAAAAAf39/Av//AAEAAAABAAAAAQAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACqVVUD////AQAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAA////Cs+6p/bSvKn/z7mn/tC6qP/Quqj/z7mn/tG7p//Nt6X3////AwAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAA////AapVVQMAAAAAAAAAAAAAAAD///8BAAAAAAAAAAAAAAAJGQAAChkAAAoZAAAKGQAAChcAAAsnAAANNhIADjYSAA4/HwAQNhIADpV2XSm+qJT3wquW/7+olP7AqZX/wKmV/76nk/7Gr5r/yLOg9VlPSE0iFQ9SJiIeO6WWhxGZZkQPEgAADhcAAAsZAAAKGQAAChkAAAoZAAAKAAAACQAAAAAAAAAA////AQAAAAB/f38CAAAAAHhdR12VfmvCo49/4qKOfuWhjX7moY1+5qGNfuahjX7moY1+5qGNfuahjX7moY1+5qGNfuahjn3ppZGB/qaSgf+mkYH/ppKB/6SQgP+olYb/l4R0/z4tI/4fDgX/IRsU/x4OBv8qGhDoiXZo5qaTg+agi3zmoY1+5qGNfuahjX7moo5+5aOPf+KVfmvCeF1HXQAAAAB/f38CAAAAAIBnU43GtKb/+PHq///48///+vX///r1///69f//+vX///r1///69f//+vX///r1///69f//+vX///n0//v28f/79fH/+/Xx//r18P/79vH/+Pb0/09DPP8PFRn/IoCv/h+f3fwih7j+FiIq/0Q2MP/18/D///z3///59P//+vX///r1///69f//+PP/+PHq/8a0pf+BZ1OMAAAAAHBWPk26qJn/////+//9/Pz9///+/Pv6/vz7+/78+/v+/Pv7/vz7+/78+/v+/Pv7/vz7+/78+/v+/Pv7/vz7+/79/Pz//fz8//38/P/6+fj//////7eyr/8PAgD/JJDK/yDA//8gsf//IL7//ySc3v4LAwD+oZqV/v////759/f+/Pv7/vz7+/78+/r+/f///v/9/Pz////7uqiZ/3BWPk2Hb1uz7OLa/v///fzy4dP/15RZ/9KHRf/TiUf/0olG/9OJRv/TiUb/04lG/9OJRv/SiUb/04lG/9OJRv/TiUb/04lG/9KJRv/TiUb/z4dF/92QS/92SSP/EyMs/yOy//8gr/z/IK/9/yCs+v8iuf//FThL/1MxF//Zj0z/0YdF/9KJRv/TiUf/0odF/9eUWf/y4dP////9/Ozi2v6Hb1uzknxpz/Ts5f////391IpH/8BUAP/EXwP/xF0A/8NdAP/EXQD/xF0A/8RdAP/EXQD/w10A/8RdAP/EXQD/xF0A/8RdAP/DXQD/xF0A/8FcAP/QYwD/ezwE/xMcIv8jpu3/ILP//yCv/v8grvv/Ibv+/x1rlv8nDAD/tlkE/8dfAP/DXQD/xF0A/8RfA//AVAD/1IpH/////f307OX/knxpz5J7ac/17uj///n1/c97Lv/IZQr/yWoT/8lqEf/JaRH/yWoR/8lqEf/JahH/yWoR/8lpEf/JahH/ymoT/8prE//KaxP/yWoT/8prE//IahP/0W4T/6lcFP8cDAL/IIG1/yC5//8grvz/IK/9/yC2//8imNj/FREQ/5FOEv/UbxH/x2gR/8lqEf/JahP/yGUK/897Lv//+fX99e7o/5J7ac+Se2nP9e7o///59f3SgDP/yWUI/8ttFP/LaxL/y2sS/8trEv/LahD/y2oR/8tqEf/KahD/y2wS/8pnDP/JZQj/yWUI/8hkB//JZQj/yGUH/8llCP/LbBP/PBoB/xlObf8iu///IK78/yCw//8gsP7/I7T+/xQtPf9eLgb/1XET/8hpEP/KahD/y2sS/8llCP/SgDP///n1/fXu6P+Se2nPkntpz/Xu6P//+fX904E0/8tpDP/LaQz/y2gK/8pmB//Mag7/zW4V/81tEv/NbRL/zW0T/8tnCv/Reif/1YU6/9WFOf/VhTn/1YU6/9WFOf/Sgzj/2nYX/2s1Bf8TIy7/I674/yCx//8gsP7/IK37/yG8//8bXYH/MRQA/8ZsFv/ObRL/zGwS/81uFP/LaAr/04E0///59f317uj/kntpz5J7ac/17uj///n1/dWFOP/LZgb/14k+//PbxP/uzrD/0Xgi/81qC//Pchj/z3AW/8xpCv/bllT//PXu///+/v////////////////////7//v7+//riyv+jXx7/FwwI/yGNyP8guP//IK78/yCu/P8guP//IY3I/xgNCP+hWRX/2HQV/8xuFP/PcBb/zWoM/9WDNv//+fX99e7o/5J7ac+Se2nP9e7o///59f3Xhzr/zGUD//PbxP////////////fm1f/UfSj/z2wM/9J3Hv/NZwT/78+w///////+/fv///////////////////////7+/v//////15ZX/y8NAP8cXoP/Ibz//yCt+/8gsP7/ILH//yOu+P8SIy3/bjoM/915GP/OcBb/0XMY/89tDv/WhTf///n1/fXu6P+Se2nPkntpz/Xu6P//+fX92Yk8/85oA//sxp////////359f//////+eve/9eCMP/Rbw//0XES/96aVv/89e////79///////////////////+/v////7/897K/+CCJf9gMQj/Ey09/yO0/v8gsP7/ILD//yCu/P8iu///GU9t/z0bAf/Tdxz/03QY/9N1Gv/RbxD/2Ig5///59f317uj/kntpz5J7ac/17uj///n1/dqKO//TcRH/1Xcb//LUt////////fv3///////67+T/2ok5/9JwDv/TdBb/2IMu/9yOQf/cjUD/241A/9yOQP/cjUD/240//9J3Hf/fehb/mFcX/xQPDv8imNj/ILb//yCv/f8grvz/ILn//yCBtf8cDAP/smYb/9x7G//Tdxz/03IS/9qKO///+fX99e7o/5J7ac+Se2nP9e7o///59f3bjDz/1XYW/9Z4Gv/VdRX/8dCu///////++/j///////vz6//dkEL/1HIQ/9Z5G//VdBP/1XQU/9V0E//VdBT/1XQU/9V0FP/VeBv/2nwd/8dzH/8pEAD/HWqU/yG8//8grvv/IK/+/yCz//8jp/D/Ehkf/4BIEv/jgR7/03ke/9V1FP/bjDz///n1/fXu6P+Se2nPkntpz/Xu6P//+fX93Y4+/9d3Fv/ZfiL/2Hsd/9d2FP/wy6b///////78+f///////ffw/+CXTf/WdBH/2X8j/9l9IP/ZfSD/2X0g/9l9IP/ZfSD/2Hwe/9Z7Hv/igyH/VCsH/xU4TP8iuP//IK/9/yCw//8grvz/Irr//xZBWv9KJQX/4oMi/9V7H//Wdxb/3Y4+///59f317uj/kntpz5J7ac/17uj///n1/d+QQP/Zehn/238h/9t/Iv/afiD/2HcT/+/In////////v36///////9+fX/4ppQ/9l5F//bgCL/2n4g/9p+IP/afiD/2n4g/9p+IP/XfSD/54Yi/41SF/8SFBf/I6Hn/yC0//8gr/7/IK77/yG7//8fdKL/IgwA/7VuJP/riST/2noY/92PP///+fX99e7o/5J7ac+Se2nP9e7o///59f3gkkH/230b/92CJP/cgSL/3IEj/92DJv/Zcwr/8cqi///////++/j///////fgyf/aehb/3YIk/9yBIv/cgSL/3IEi/9yBIv/dgSL/24Ai/+OEIv/BdCP/HwwA/x94qf8gu///IK77/yCv/v8gtP//IaDj/x0cG/8jDAD/cUQY/9l9HP/llEH//fj1/fXu6P+Se2nPkntpz/Xu6P//+fX94pRD/91/HP/ehCX/3oMk/9+GKP/dfRj/45ZF//nq2f///v7//vz5///////wxpv/3HwX/9+FJ//egyT/3oMk/96DJP/egyT/3oMk/96DJP/dgyT/5Yko/04oB/8WQVr/Irn//yCu/P8gsP//IK/+/yCy//8hoeH/H2SH/w4PE/9FJQj/25JF///79f307ej/kntpz5J7ac/17uj///n1/eSWRf/ggh7/4IYn/+GIKv/efhj/5pxN//z17f///////vz6///////007D/4IMh/+CFJf/hhib/4IYl/+CGJv/ghib/4IYm/+GGJv/ghSb/4IYm/+OJKf9JJwr/Fyw4/yKy/P8gsP7/ILD//yCw//8gr///ILP//yG+//8llMz/Dg8U/11FL/////j99O3o/5J7ac+Se2nP9e7o///59f3mmUb/4YQg/+OLLf/ggBn/6KJX//348v////////z5///////zz6f/4YId/+KHJv/iiSn/4ogo/+KIJ//iiCj/4ogo/+KIKP/iiCj/34cn/++QKf+ZXiD/EAkI/yOKw/8guP//IK78/yCw//8gr/7/IK/+/yCv/f8gq/n/IL7//yOAsv8RAgD/v7u4/f769P+OeGbPkntpz/Xu6P//+fX955tI/+SJJf/jhB3/66lh//779/////////z6///////zyp7/44Qd/+SLKv/ljCv/5Isq/+SLKv/kiyn/5Isq/+SLKv/kiyr/5Isp/+OKKf/tki7/UiwK/xU5Tv8juv//IK79/yCw//8gr/7/ILL//yC0//8gr/3/IK/+/yCv/P8juP//ESQu/2pdVP3//Pf/jndmz5J8ac/17uj///n1/emeTP/khRz/7atj///9+v////7///z6///////zx5b/5IUd/+aOLf/mji3/5o0s/+aNLP/mjSz/5o0r/+aNLP/mjSz/5o0s/+aNK//pjyz/3osu/zIWAf8bZY7/Ibz+/yCu+/8gr/7/ILX//yCn8f8joeX/ILf//yCy//8grfv/Ir3+/xdUdP9BLiP99O/q/5N8a8+SfGnP9e7o///59v3roE3/5oYb//rn0f////7//vz6///////zw47/5oge/+mRMP/okC7/6JAu/+iQLv/okC7/6JAu/+iQLf/okC7/6JAu/+iQLv/njy3/7ZIu/9eIL/8qEgH/HXKi/yG7//8grfr/ILL+/yGq7/8cMDv/EQ8T/x48Sv8goeX/ILH9/yG7//8aY4v/NiMY/ezn4v+Wfm3Pknxpz/Xu6P//+fX97KJP/+iJHf/1yZj////////////zv4X/6Yof/+uUMv/qkzD/6pIv/+qTMP/qkzD/6pMw/+qTMP/qki//6pMw/+qTMP/qkzD/6pIv/+yUMP/jkDL/NBgC/xtii/8hvP7/IKz4/yG5//8bSGL/MxUA/4ZYJP8lBwD/HnCd/yC5//8iuv7/F1Jy/0IvJP318Ov/knxrz5J8ac/17uj///n1/e6jT//skSr/7JQw//Kyaf/wqlv/648m/+2WNP/slTL/7JUx/+yVMf/slTL/7JUy/+yVMv/slTL/7JUx/+yVMv/slTL/7JUy/+yVMf/qkzH/9502/1s0Dv8UMkX/I7j//yCs+P8iu///GVV2/zkcBf/7ozv/VC8N/xQ8VP8iuf7/I7X//xAhKv9uYVn9//34/453Zs+SfGnP9e7o///59f3wpVD/7pQt/+6YNf/tkij/7ZMr/++ZNv/umDT/7pgz/+6YNP/ulzP/7pg0/+6YNP/umDT/7pg0/+6XM//umDT/7pg0/+6YNP/umDP/65Yz//ufNv+tcCr/EQYD/ySCtf8gvP//ILT8/yKMxv8SCAT/x4Ev/5thIv8OEhf/I7T//yN9rv8TAgD/xcG+/f758/+OeGbPknxpz/Xu6P//+fT98adR//CYMf/wmzj/8Zw5//CbOP/wmzf/8Js3//CbN//wmzf/8Jo2//CbN//wmzf/8Js3//CbN//wmjb/8Js3//CbN//wmzf/8Js3//CaNv/vmTb/+KA5/1w6GP8NERj/JpLI/yHA//8jtP//Dh4q/4dTHP/bjzX/Fg4K/yReff8MFBv/Z0sx////+f3z7Of/kntpz5N9a8/17eb///z7/fOtW//xlCb/8ps1//KaMv/ymjL/8poz//KaM//ymjP/8poz//KaMv/ymjP/8poz//KaM//ymjP/8poy//KaM//ymjP/8poz//KaM//ymjL/8Zky//WcM//qljP/Ti4P/wwHCP8dWXf/JaTc/xtNaf9AIQb/9582/1g5F/8HAAD/Vi8G/+6sXP/9/fv99Ozm/5N9a8+Kcl+98eff/f///fz44MX/9a1W//WoTP/1qU7/9ahN//WoTf/1qE3/9ahN//WoTf/1qE3/9ahN//WoTf/1qE3/9ahN//WoTf/1qE3/9ahN//WoTf/1qE3/9ahN//WpTf/zp03/+atO//SpT/+EYDj/KxcM/xQLBf8HCAr/Qy4b//isUP/qoUv/vYZE//SsV//848b///39/PHn3/2Kcl+9dVlEZMm4q//////6+ff3/vn18v758en/+fHq//nx6v/58er/+fHq//nx6v/58er/+fHq//nx6v/58er/+fHq//nx6v/58er/+fHq//nx6v/58er/+fHq//nx6v/58er/+fHq//fw6f/68un///vu/+jk4f+0raj/lYyH/9zUzv/79e7/+vHp///46//69fL++Pb3/v////rJuKv/dlpFYz8AAASGbluy3c7C///89/////z////+/////v////7////+/////v////7////+/////v////7////+/////v////7////+/////v////7////+/////v////7////+/////v////7////+///+/f/////////////////////////+/////v////7////8///89//dzsL/hm5bsj8AAAT///8BbW1IB4JoU4mjj37isqKU+LKhk/uyoJL8sqCS/LKgkvyyoJL8sqCS/LKgkvyyoJL8sqCS/LKgkvyyoJL8sqCS/LKgkvyyoJL8sqCS/LKgkvyyoJL8sqCS/LKgkvyyoJL8sqCS/LKgkvyyoJL8sZ+S/K+dkPyvnY/8sZ+R/LKgkvyyoJL8sqGT+7KilPijj37igmhTiW1tSAf///8BAAAAAQAAAAAAAAAAMxEAD2E8JCpgPictYD4nLV48Ji5ePCYuXjwmLl48Ji5ePCYuXjwmLl48Ji5ePCYuXjwmLl48Ji5ePCYuXjwmLl48Ji5ePCYuXjwmLl48Ji5ePCYuXjwmLl48Ji5ePCYuXjwmLl48Ji5ePCYuXjwmLl48Ji5ePCYuYD4nLWA+Jy1hPCQqMxEADwAAAAAAAAAAAAAAAf9AAAL/AAAA/oAAAX8AAAD8AAAAPwAAAP0AAAC/AAAA/oAAAX8AAADwQAACDwAAAM/+AH/zAAAAsAAAAA0AAABAAAAAAgAAAIAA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Ef/LaxH/y2sR/8tqEP/LbBP/y2oQ/8ppDf/KaQ7/ymkO/8ppDv/KaQ7/ymkO/8dnDf/XcRL/hkwV/xMGAf8ieaj/ILr+/yCu+/8gsP//IK/+/yCy//8iqfP/Fx8l/0UlC//QbhL/ymoR/8pqEP/LaxH/y2sR/8tsEv/JZQf/7dG2//////3k2c//hWxYw4VsWMPk2c///////e7Rtv/KZwn/zW4U/8xsEv/JZAP/yWIB/8toCv/NbxX/zGwS/8xtEv/MbRL/zG0S/81tFP/KZgj/zW0T/890Hv/PdB7/z3Qe/890Hv/PdB7/z3Qe/85zHf/QbA3/tF8O/yIPA/8eSV//ILn//yCu/P8gsP//ILD//yCu/P8guv//Hkph/yENAf+1YxX/0m8S/8tsEv/MbRL/zG0S/81uFP/KZwn/7tG2//////3k2c//hWxYw4VsWMPk2c///////e7St//MaQv/zm8V/81tEf/iqnX/6b6W/9aHO//LZgX/z3EY/85vFP/ObxT/znAW/8xoCf/bllT/9+fY//rx6P/78ur/+/Lq//vy6v/78ur/+vLp//rx6P/z3Mb/2YMx/0UjBv8XICX/Iqny/yCy//8gr/7/ILD//yCu+/8guv7/Inqp/xMGAf+HTRb/2nUU/8ttFP/ObxT/zm8U/85wFv/MaQr/7tK3//////3k2c//hWxYw4VsWMPk2c///////e/St//ObQ//zWkJ/+azg/////////////338//blE//zGYE/9F0Gv/QcRb/z3AU/9BxF//57eL/////////////////////////////////////////////////+9Os/3c9Bv8TCgf/I4W6/yC5//8grvz/ILD//yCv/v8gtP//IqLo/xUXGf9TLw//2XYW/85wFf/PcRX/0HEW/9ByF//Oawz/79K3//////3k2c//hWxYw4VsWMPk2c///////e/TuP/QbxH/z2sL//Pawf/+/fv//fr2///////++/n/3ptZ/85oBf/Sdhz/0XIW/9J0Gf/57eL/////////////////////////////////////////////////99Gt/6taCv8cCwL/IFZy/yC7//8grvv/ILD//yCw//8gr/3/Ibf//x09T/8pEwT/w20Z/9V1F//Qchf/0XMX/9J0Gf/QbQ7/79O4//////3k2c//hWxYw4VsWMPk2c///////e/TuP/ScRL/0W8O/+GiZP///////v79///9/P////////79/+GhY//Pagf/1Hkf/9FvD//fm1j/+OjZ//vy6f/78+r/+/Pr//vz6//78+v/+/Lq//vy6f/03cf/2YU0/9JyFP88IQv/GSgx/yGv+v8gsf//ILD//yCw//8grvv/ILv//yJulv8UBQD/mFga/957Gf/Qcxj/03UZ/9N2Gv/RcA//79O4//////3k2c//hWxYw4VsWMPk2c///////fDUuf/TchH/1Xke/9JvDP/lrHT////////+/v///fz///7+///////kqW7/0WwI/9V6H//TcRH/1Xgc/9d+Jv/Xfib/134m/9d+Jv/Xfib/134l/9d+Jv/UdBX/0XET/+J/Hf9uQRX/EgsJ/yOQzP8gt///IK79/yCw//8gr/3/ILb//yOZ2f8TDw//YjoU/+B+G//SdRr/1Xca/9V4HP/TchH/8NS5//////3k2c//hWxYw4VsWMPk2c///////fDUuf/VdBP/13oe/9d7H//Tbgr/5Khr///+/v////7///38///+/f//////57B6/9NvCv/XfCH/1nkc/9Z3Gf/Wdxn/1ncZ/9Z3Gf/Wdxn/1ncZ/9Z3Gf/Xeh3/1Hkd/+B+HP+lYR3/FwYA/yFjhv8gu///IK37/yCw//8gsP//ILD+/yGz/v8aMT3/MxoH/9B3Hv/Yehz/1nkc/9d6Hv/VdBP/8NS5//////3k2c//hWxYw4VsWMPk2c///////fHVuf/WdhX/2Hwf/9h7Hv/ZfiL/1XEM/+SkY//+/fv////////9/P///v3//////+q3hf/VcQ3/2Hwg/9h8H//YfB7/2Hwe/9h8Hv/YfB7/2Hwe/9h8Hv/Yex7/13sd/9p8Hv/QeB//MRkH/xszQf8htP//IK/+/yCw//8gsP//IK37/yC7//8hYIL/GAcA/6lkHv/ffx7/1Xod/9h8H//WdhX/8dW5//////3k2c//hWxYw4VsWMPk2c///////fHVuv/YeBb/2n4h/9p9H//afR//2oAk/9dzDv/koFv//vr3/////////v3//v38///////svpD/2HcU/9p+If/afR//2n0f/9p9H//afR//2n0f/9p9H//afR//2X0f/9d8H//lhCH/YToV/xMQEP8jm93/ILX//yCv/f8gsP//IK78/yC4//8jjsn/EQoI/3VHGv/ziyH/13wf/9h9If/YeBb/8dW6//////3k2c//hWxYw4VsWMPk2c///////fLWuv/aexj/3IEi/9uAIf/bgCH/238h/9yCJf/ZdhD/5J5W//zz6v///v3///7+//79+///////6rN6/9l4FP/cgST/24Ah/9uAIf/bgCH/24Ah/9uAIf/bgCH/24Ah/9h+IP/nhiL/ml4f/xMFAP8icJr/ILv//yCu+/8gsP//ILD+/yCx//8hrvn/HCQp/y4YB/+YXSD/3YEh/+OEI//XeRj/8ta6//////3k2c//hWxYw4VsWMPk2c///////fLWu//cfRr/3YIk/92CI//dgiL/3YIj/92BIv/ehiv/2HEF/+qxd/////////78///9+//+/fz/9t7F/9t6Ff/dgyX/3YIi/92CIv/dgiL/3YIi/92CIv/dgiL/3YIj/9yBIv/hhCP/y3kk/yYRBP8dQFL/Ibj//yCu/f8gsP//ILD//yCu/P8guP//IGSG/xwSDf8RBQH/QysU/8BzI//mghr/79W7//////3k2c//hWxYw4VsWMPk2c///////fLXu//dfxv/34Qm/9+EJP/fhCT/34Qk/9+GKP/cexT/5qFZ//zz6v///v7///7+//79+///////7LV8/918F//fhSf/34Qk/9+EJP/fhCT/34Qk/9+EJP/fhCT/34Qk/96DJP/cgiT/6Iom/1s2E/8UFxr/IqHn/yC0//8gr/7/ILD//yCw//8gsP7/ILT//yGh4f8jXXn/FQwJ/yQYD/+4ahn/+9y8//////3k2c//hWxYw4VsWMPk2c///////fPXvP/fgR3/4IYn/+CGJv/ghib/4Ygq/959Ff/opl///vv3/////////v3///38///////ww5P/3n8b/+CGJ//ghib/4IYm/+CGJv/ghib/4IYm/+CGJv/ghib/4IYm/+CFJf/ehSX/6Ysn/1k5Gf8VBgD/IojA/yC4//8grvz/ILD//yCw//8gsP//IK/+/yC0//8gvv//JIS1/xgSEP8uGQn/5tK9//////3j2M//hWxYw4VsWMPl2c///////fPYvP/hgx//4ogp/+KIJ//iiiv/4H8X/+usav///fv////////9/P///v3//////+++iv/ffxf/4ogp/+KIKP/iiCf/4ogn/+KIJ//iiCf/4ogn/+KIJ//iiCf/4ogn/9+GJ//tjij/pmcj/xMGAf8iS2D/ILX7/yCv/P8gsP//ILD//yCw//8gsP//ILD//yCv/f8grPn/IL///yR3pf8OAAD/d3Nw//////3i18//hWxYw4VsWMPl2c///////fTZvP/jhSD/5Isr/+SLLP/hgRj/7bN0/////v////7///78///+/f//////77qB/+GBGP/kiyz/5Ioq/+SKKf/kiin/5Iop/+SKKf/kiin/5Iop/+SKKf/kiin/44op/+GJKf/tkCv/VDQV/xQSE/8jnuL/ILb//yCv/f8gsP//ILD//yCv/f8grvz/IK/+/yCw//8gsP//IK77/yG3//8dND//KBcO/+7s6v3q39f/gmlWw4VsWMPl2c///////fTZvf/khyL/5o4u/+OFHf/vuX7////////+/v///vz///7+///////vtnn/44Ma/+aOLv/ljCv/5Ywq/+WMK//ljCv/5Ywr/+WMK//ljCv/5Ywr/+WMK//ljCv/5Isq/+mOK//VhCv/KhQE/x1AVP8huP//IK79/yCw//8gsP//IK7+/yC0//8guv//ILT//yCv/v8gsP//IK37/yC7/v8jc57/EQAA/7m2tP3y6OD/gGdTw4VsWMPl2dD//////fXavf/miyb/5okj/++zcf////////79///+/P////////79/++zcf/lhRv/55Aw/+eOLP/njiz/544s/+eOLP/njiz/544s/+eOLP/njiz/544s/+eOLP/njiz/5Y0s//CTLf++eCr/GwgA/yBgg/8gu/7/IK37/yCw//8grv3/ILf//yCb3v8jfK7/IaPm/yCz//8gsP7/IK78/yC3//8jkc3/DgEB/5SPjP316uL/gGdTw4VsWMPl2dD//////fXavv/ojSj/54oj//nhx////fz//vv3///////+/Pn/77Bq/+eHHv/pkjL/6ZAu/+mQLv/pkC7/6ZAu/+mQLv/pkC7/6ZAu/+mQLv/pkC7/6ZAu/+mQLv/pkC7/5o8t//OWL/+4dSr/GAcA/yFpkP8gu///IK37/yCv/f8gtP7/IKfq/x8pLv8RAQD/GhQR/yBSav8gtf//IK78/yC2//8jmNj/DgMA/4qEgP306uL/gGdTw4VsWMPl2dD//////fXbvv/qkCr/6Ywk//TGkf////////////759P/vrWL/6Iog/+uUNP/qki//6pIv/+qSL//qki//6pIv/+qSL//qki//6pIv/+qSL//qki//6pIv/+qSL//qki//6JEv//KXMf/Hfy7/HgoA/x9ZeP8gu///IK37/yCw/f8gs/z/HztL/x8MAP92UCX/QScP/xgTEf8hoef/ILL//yC3/v8jjMX/DgAB/5uWk/316uL/gGdTw4VsWMPl2dD//////fbbv//rkCn/7JUy/+uTL//0wYf/99Cj/++mU//qjiT/7JY1/+yUMf/slDH/7JQx/+yUMf/slDH/7JQx/+yUMf/slDH/7JQx/+yUMf/slDH/7JQx/+yUMf/slDH/65Qx/+6VMf/lkjL/NR0J/xoxPf8htP//IK/9/yCv/f8htf7/HTlJ/yYTB//0mzX/oWkp/w8DAf8jeqn/ILf+/yC5//8iZYn/FAEA/8fEwv3x5t7/gWhVw4VsWMPl2dD//////fbcv//tkiv/7pc1/+2WMv/skCb/7I8k/+2TLP/umDX/7ZYy/+2WM//tljP/7ZYz/+2WM//tljP/7ZYz/+2WM//tljP/7ZYz/+2WM//tljP/7ZYz/+2WM//tljP/7ZYy/+qUMv/8nzX/cUog/xAGBP8kicD/ILr//yCq9v8gvP//InGa/xECAP+scCz/3o8z/x8NAv8eSF7/Ibz//yKs9v8ZISX/Nikh//j29f3n3NT/hGtXw4VsWMPl2dD//////ffdwP/ulS3/75k2/++ZNf/wmjf/8Jo4/++ZNv/vmTT/75k0/++ZNP/vmTT/75k0/++ZNP/vmTT/75k0/++ZNP/vmTT/75k0/++ZNP/vmTT/75k0/++ZNP/vmTT/75k0/+2XNP/2nTX/0IYx/x4QCf8fKi//Iavx/yC2//8gsvv/I5na/xENDf9pRBz//6Y5/0ouEv8WHCD/IrP8/yVde/8MAAD/l5KP//////3h187/hWxYw4VsWMPl2dD//////ffcvv/wly//8Zw5//GbNv/xmzb/8Zs2//GbNv/xmzb/8Zs2//GbNv/xmzb/8Zs2//GbNv/xmzb/8Zs2//GbNv/xmzb/8Zs2//GbNv/xmzb/8Zs2//GbNv/xmzb/8Zs2//GbNv/tmTb//qM4/5RiKf8MAgL/IjZA/yKi4f8gvP//Ibr//xoyQP8xGwj/+KI6/4taI/8MCw//KEVT/w4KDP9RMhL/+ODD//////3k2dD/hWxYw4VsWMPl2dD//////fjm0v/ymTD/8ps0//KdOP/ynTf/8p03//KdN//ynTf/8p03//KdN//ynTf/8p03//KdN//ynTf/8p03//KdN//ynTf/8p03//KdN//ynTf/8p03//KdN//ynTf/8p03//KdN//ynDf/8Js3//2jOP+GWib/EAUC/xgZG/8jZYX/I6Tb/yRhgv8XBwP/v34x/9+TNP8nGxH/DAMC/0wyFv/nky7/++jR//////3l2dD/hWxYw4BmUrHd0cf+///7/Pr39//3y5f/9J87//SfOv/0nzr/9J86//SfOv/0nzr/9J86//SfOv/0nzr/9J86//SfOv/0nzr/9J86//SfOv/0nzr/9J86//SfOv/0nzr/9J86//SfOv/0nzr/9J86//SfOv/0nzr/9J86//OeOf//pzv/r3Uv/zklEv8SAAD/EAcB/xQUEv8LBAL/uXku//+rPf/WjDT/sXYw//GeOv/9z5j/+Pb2////+/zd0cf+gGZSsXZaRmW5ppf/////+/jz7//6+fn/+u3g//ro1P/66NX/+ujV//ro1f/66NX/+ujV//ro1f/66NX/+ujV//ro1f/66NX/+ujV//ro1f/66NX/+ujV//ro1f/66NX/+ujV//ro1f/66NX/+ujV//ro1f/66NX/+ujV//no1f/359X///DX//Tn1/+yr63/eHBr/1VMRv+UjIb/++vZ//jm1P//7Nb///DW//vu4P/5+Pn/+fPv//////u5ppf/dlpGZY1xVQmFbVnQ39HH//////n/+fX9/Pn4/vz6+v78+vr+/Pr6/vz6+v78+vr+/Pr6/vz6+v78+vr+/Pr6/vz6+v78+vr+/Pr6/vz6+v78+vr+/Pr6/vz6+v78+vr+/Pr6/vz6+v78+vr+/Pr6/vz6+v78+vr+/Pr6/vz6+v78+vr++fj5/v/7+v7////+/////v////7////+/Pv6/vz6+v77+fr++fj6/vv5+P7/+fX9////+d/Rx/+FbVnQcXFVCQAAAACCZ1IljHNf3Mu6rf/w6eL/+fLs//ny7P/58uz/+fLs//ny7P/58uz/+fLs//ny7P/58uz/+fLs//ny7P/58uz/+fLs//ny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'

$TrayIconBase64 = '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3P/ov5T/3X8b/96DIv/dfxv/3X8b/91/G//rtXz/++/i//vv4v/77+L/QDgz/yCg5v8gsP//ILD//x9LYv+kYBj/3X8b/+i/lP/v5dz/7+Xc/+i/lP/uvoz//v37/+qvcP/dfxv/3X8b/+6/jf////////////////9zYE3/IHqr/yCw//8gsP//IHGe/3VGFf/dfxv/6L+U/+/l3P/v5dz/6L+U/+7Ajv////////38/+mraf/dfxv/4Y00/+WfVP/ln1T/5Z9U/5xgIv8fU2//ILD//yCw//8gmNn/RisS/91/G//ov5T/7+Xc/+/l3P/ov5T/3YAd//PSrv///////v37/+inYv/dfxv/3X8b/91/G//dfxv/yXQa/x8tNP8gsP//ILD//yCw/v8hJif/xnMa/+i/lP/v5dz/7+Xc/+i/lP/dfxv/3oEf//TWtf///////vv5/+WeUv/dfxv/3X8b/91/G//dfxv/OyUS/yCg5/8gsP//ILD//x9wnP8oJSD/qpR+/+/l3P/v5dz/6L+U/91/G//dfxv/5qJZ////////////7r2K/91/G//dfxv/3X8b/8NwGf8lJyX/IKHo/yCw//8gsP//ILD//yCc4f8lKyz/z8W9/+/l3P/ov5T/3X8b/+WcTv/9+fT///////bdw//egyL/3X8b/91/G//dfxv/d0cV/yBslv8gsP//ILD//yCw//8gsP//ILD//yBvmv97cWr/7+Xc/+i/lP/kmEf//ffx///////34cr/3oUl/91/G//dfxv/3X8b/91/G/9YNRP/II3I/yCw//8gqfP/H1Vx/yB8r/8gsP//IJDO/1lPSP/v5dz/6L+U//PSrv//////+OTP/9+GKP/dfxv/3X8b/91/G//dfxv/3X8b/2c+FP8gfbD/ILD//x9njf9aNhP/JSIe/yCu/P8ggbb/aF9Y/+/l3P/ov5T/45VC/+7BkP/fiCv/3X8b/91/G//dfxv/3X8b/91/G//dfxv/p2EY/x85R/8grvv/IIa+/1s3E/9PMRP/II/L/x8+Tf+tpJz/7+Xc/+jAlv/dfxv/3X8b/91/G//dfxv/3X8b/91/G//dfxv/3X8b/91/G//dfxv/aT8U/x9CVP8gjcj/LSAV/4FMFv8fJyr/aV5W/+7k2//u5dvY7uHU/+jAlv/ov5T/6L+U/+i/lP/ov5T/6L+U/+i/lP/ov5T/6L+U/+i/lP/nvpT/nY6B/0xDPP9ZT0f/4ruT/7elk//t4NP/7uXb2PHj2Tfv5dzY7+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dz/7+Xc/+/l3Njx49k34ABwAOAAcADgAHAAgAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAoAAAAGAAAADAAAAABACAAAAAAAGAJAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAPbt51b37+j79+/o//fv6P/37+j/9+/o//fv6P/37+j/9+/o//fv6P/37+j/9+/o//fv6P/37+j/9u7n/Pbt51YAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAPfv54D37+j/9+/o//fv6P/37+j/9+/o//fv6P/37+j/9+/o//fv6P/v5+D/2dHK//Pr5P/37+j/9+/o//fv54AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAPbt51b27uf89+/o//fv6P/37+j/9+/o//fv6P/37+j/9+/o/52Vjv8pIBr/HxoW/zEoIv+zqqT/9u7n/Pbt51YAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAyLKf/8iyn//Isp//oY5+/yAfHf8gjMf/ILD+/yB9sP8eFxP4IhkRHgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAPDm3DPu49t67+XbgO/l24Dv5duA7+XbgO/l24Dv5duA3My+/9zMvv/czL7/d2ph/x9UcP8gsP//ILD//yCw//8fQlT/a2Far+/l24Dv5duA7uPbevDm3DMAAAAA7uPbXu7k2/3v5dz/7+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dz/7+Xc/+/l3P/v5dz/i4F6/x9LY/8gsP//ILD//yCw//8gaZH/YVdQ/+/l3P/v5dz/7+Xc/+7k2/3u49te7+Xc4u/l3P/ou43/5a1y/+Wtcv/lrXL/5a1y/+Wtcv/lrXL/5a1y/+Wtcv/lrXL/tIVU/x8mKP8gsP//ILD//yCw//8gkM3/LiQd/+Sscv/lrXL/6LuN/+/l3P/v5dzi7+Xc/+7h1P/dfxv/3X8b/91/G//dfxv/3X8b/91/G//dfxv/3X8b/91/G//dfxv/2Hwb/yUaEP8gmdv/ILD//yCw//8grvz/Hx4d/7psGf/dfxv/3X8b/+7h1P/v5dz/7+Xc/+7g0v/dfxv/3X8b/91/G//dfxv/3X8b/91/G//dfxv/7LZ9/+y5gv/suYL/7LmC/1RDNP8gc6D/ILD//yCw//8gsP//H0JV/4tSFv/dfxv/3X8b/+7g0v/v5dz/7+Xc/+7g0v/dfxv/56Zg/+msa//dfxv/3X8b/91/G//dfxv//////////////////////4+Hgf8fTGT/ILD//yCw//8gsP//IGmR/1w3FP/dfxv/3X8b/+7g0v/v5dz/7+Xc/+7g0v/ikz7////////////vw5T/3X8b/91/G//dfxv///7+/////////////////7+lif8fJin/ILD//yCw//8gsP//II/M/y0eEf/cfhv/3X8b/+7g0v/v5dz/7+Xc/+7g0v/fhyr//PLo////////////7r6L/91/G//dfxv/4Iou/+CMMv/gjDL/4Iwy/9mAI/8lGRD/IJnc/yCw//8gsP//IK77/x8eHP+7bBn/3X8b/+7g0v/v5dz/7+Xc/+7g0v/dfxv/45RB//z07P///////////+y5gv/dfxv/3X8b/91/G//dfxv/3X8b/91/G/9PMBP/IHOg/yCw//8gsP//ILD//x9CVP+JURb/3X8b/+7g0v/v5dz/7+Xc/+7g0v/dfxv/3X8b/+OXRv/99vD//////////v/rtHn/3X8b/91/G//dfxv/3X8b/91/G/9+Sxb/H01l/yCw//8gsP//ILD//yByn/8iGhT/c0QV/+vd0P/v5dz/7+Xc/+7g0v/dfxv/3X8b/91/G//ln1P////////////+/fv/3oQk/91/G//dfxv/3X8b/91/G/+GTxb/HzE6/yCw//8gsP//ILD//yCw//8gmdv/HzE7/3FnYP/v5dz/7+Xc/+7g0v/dfxv/3X8b/96CIf/12r3////////////23sX/3X8c/91/G//dfxv/3X8b/9N5Gv8qHBH/IIe//yCw//8gsP//ILD//yCw//8gsP//IKDm/x8fHf/CuK//7+Xc/+7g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bK7d0MT/+PDp//ny7f/58u3/+vLt//ry7f/68u3/+vLt//ny7f/68u3/9u/q/+vl4f/r5uL/6ePf/+7s6v+8tK7/GA0I/x1df/8jjLn/HlNv/zMkGv/d1s///Pfz//jx6//58u3/+fLt//jw6f/d0MT/lH5srh8AAAiCalZ/59rQ//////r9+PT7+u/m+/vx6Pv78Of7+/Dn+/vw5/v78Of7+/Dn+/vw5/v78Of8+/Dn//vw5//47eT///n0/2dVSf8RT3D/JMf//R+3//0kxf/8CzVN+4BtYvv/+vX79+3k+/vx6Pv67+b7/fj0+/////rn2tD/g2tXfqCMe9P//fv98t7M/cx4LP/Iaxj/yG0b/8htGv/IbRr/yG0a/8htGv/IbRr/yG0a/8htGv/IbRr/yG0a/8hsGv/NcR3/QBwB/xl9tf8iufz/IKn1/yG5/P8af7f/ORoD/8hvHf/IbRr/yG0b/8hrGP/MeCz/8t7M/f/9+/2hjHvSp5KA2v/////grX7+wlYA/8hnDv/HZQv/x2QK/8dkCv/HZAr/x2QK/8dkCv/HZgz/yGYN/8hmDf/HZg3/xWUN/9JuEP9fKgD/FFZ8/yO8//8grfr/ILP//yCl7/8cHx//plIG/85oC//FYwr/yGcO/8JWAP/grX7+/////6eSgNqmkX/a/////+KvgP7HYQL/y20W/8poDf/LbBP/y2sS/8trEf/LaxH/y2sS/8llCP/IYgP/yGID/8hiA//FYQP/0mkG/5NIBf8VKzf/IrL8/yCw/v8grvz/I7r//xM/Wv94OQP/13MU/8hpEf/LbRX/x2EC/+KvgP7/////ppF/2qaRf9r/////47GC/sliAv/MbBH/0Xkm/8toC//NbBL/zW4U/81uFP/LaQz/1ok//92bXf/cmlz/3Jtd/9uaXP/emVj/wmwc/ykXDP8dk9T/Ibf//yCs+f8iu/7/F3Ch/0YfAf/Schb/zGwS/81vFv/JYwL/47GC/v////+mkX/appF/2v/////ltIX+ymAB/+i5jf/89vD/6sGa/81qC//PcRb/zmsN/9mNRP///v7////////////////////////////417b/UR8A/xZkkf8ivf//IKz5/yC1//8fnOL/IhsV/7lkE//Ucxb/z3IZ/8xmBf/ksoP+/////6aRf9qmkX/a/////+a1hv7MYwD/9uXT////////////7syr/9FwEv/PbAv/3JJK///+/f////////////////////////////zat/+IQAD/EzVK/yO3//8gr/3/IK/9/yO3//8TM0f/i0cJ/957G//QdBv/zmoH/+a0hP7/////ppF/2qaRgNr/////57aH/tBpBv/cj0P/+/Lq////////////8dO1/9R1F//ScA//3ZJI/+KiYv/ioWL/4qJi/+KiYv/gnl3/238j/7xnFP8iHBb/H53j/yC1//8grPn/I73//xVhjf9WKAL/3n4e/9N3Hf/RbQr/57WF/v////+mkYDappGA2v/////ot4b+1HIP/9V0E//cjDz/+vDl////////////9Nm//9d7Hv/UcQ3/1HIQ/9RxDv/UcQ7/1HEP/9RxD//VeBr/3H8h/0giAv8Xb6H/Irz+/yCs+f8ht///HZHT/ysaDf/Jchz/2Hwg/9NwDP/ot4b+/////6aRgNqmkYDa/////+m5h/7Wcw//24Em/9d2E//dizb/+u3h////////////9t/I/9uCKP/ZfR//2n8j/9p/Iv/afyL/2n4i/9Z7H//nhiP/f0IJ/xI+Wf8juv//IK78/yCw/v8isvz/FCk2/6JbFf/wjSj/0nEP/+m4h/7/////ppGA2qaRgNr/////67qJ/tl3Ev/cgST/3IIl/9p7Gv/ehy7/+OXR//79+///////9Ne5/9p6Fv/cgSP/3IAh/9yAIf/cgCH/2n8h/+SFI/+2aBn/Gh4g/yGn8f8gs///IK36/yG8//8bWHn/OQ8A/6NiH//ifhT/6rqI/v////+mkYDappGA2v/////svIr+3HoU/96FJv/fhSf/3X8c/+CKMP/45dH//v37///////12Ln/3H0Z/96EJv/egyT/3oMk/96DJP/egyP/3oMk/+CGJ/9DIgf/GHes/yK6//8grfv/ILL+/yGn6/8aZ47/ERkh/3E4Bf/0w4/+/v7+/6aRgNqmkYDa/////+29i/7efhb/4Yot/9+AG//kkz3/++/i////////////+OLK/+GKLf/ghCP/4Ycn/+GGJv/hhib/4YYm/+CGJv/ihyb/24Up/zsbAv8Za5r/Irv//yCu/P8gr///ILH//yK///8koN//CxIa/5mEcv7/////oo5/2qaRgNr/////7r+M/uGCHP/ihCD/55pH//zy5/////////////few//jiSn/4oYj/+OKKv/jiSj/44kp/+OJKf/jiSj/4Ico//GTLP+QUhT/Dyw+/yO1/P8gsP7/IK/+/yCw//8grvz/IKn2/yK///8bfbL/MSMb/vTx7f+plofappGA2v/////wwY/+44EW/+qhUf/99ez////////////32rv/5Yon/+WKJ//mji3/5owr/+aNK//mjSv/5o0r/+WMK//jiyv/8JUw/1gtBv8UZpX/I77//yCt+v8gs///IbP//yK3//8gtv//IK/9/yKx/f8UHyT+x7y0/7WjldqmkYDa//////HDkf7lgxX/++rX////////////99ez/+eMJv/ojiv/6JEw/+iQLf/okC3/6JAt/+iQLf/okC3/6I8t/+ePLf/slDH/RyYI/xd7s/8iuf7/IK/8/yGs8v8ZPlP/FS5A/yGHvP8gtf7/I7f//xAsO/6xopn/uKia2qaSgNr/////8sWS/uiGGP/1y5v//vjy//bRpv/pjib/6pIv/+uUMv/rkzD/65Mw/+uTMP/rkzD/65Mw/+uTMP/qki//6ZEv//SbNf9VLQj/FWuc/yK5/v8iuf//FlmA/1EmAf92PQj/FTJF/yK4//8jsv//EyIq/sG1rf+2ppbappKA2v/////zxpL+7I4j/+2VMP/vnkP/7JIr/+2WMf/tlzT/7ZYy/+2WMv/tljL/7ZYy/+2WMv/tljL/7ZYy/+2WMv/qlDL//KE3/41TFv8PMkj/Jbr//yK5/P8Ub6T/VC8N/9mMM/8fGhb/Iav4/x6Qzv8pHBX+7urm/6uZitqlkoHZ//////TGkf7vkyn/8Jw7/++YM//wmzj/8Jo4//CaN//wmjf/8Jo3//CaN//wmjf/8Jo3//CaN//wmjf/8Jo3/+6ZNv/znDf/5JQ3/zAaCf8XZZP/Jsf//yGq8/8bHBz/0YYw/08uD/8Xa5z/DCs9/4ZwYP7/////o4+A2aaSgdv/////9syc/vGQHv/ymTD/8pgu//KYLv/ymC3/8pgt//KYLf/ymC3/8pgt//KYLf/ymC3/8pgt//KYLf/ymC3/8pgt/++WLf/8njD/wnol/yQOAP8QRGH/IZ7W/wwzTP+bWBH/pWki/wUBAv9gMQD/9s+g/v3+//+mkoHbnId2yP/69v378uj89L18//SyZP/1tGj/9bRn//W0Z//1tGf/9bRn//W0Z//1tGf/9bRn//W0Z//1tGf/9bRn//W0Z//1tGf/9bRn//KyZv//u2n/1qJj/2JKOP8qIRz/EhQW/513Tf/9vWz/yJZb//S+ff//8+j8//n2/ZyHdch4X0hb08O3///////////9/////f////3////9/////f////3////9/////f////3////9/////f////3////9/////f////3////9/////f////3////9/////e7q5/3g2dX9/////f////3////9/////f/////Tw7f/eF9IWwAAAACEa1d3vayd8dnMwv/bzsT/287E/9vOxP/bzsT/287E/9vOxP/bzsT/287E/9vOxP/bzsT/287E/9vOxP/bzsT/287E/9vOxP/bzsT/287E/9nNw//ZzcT/4NTL/+PXzv/bz8X/287D/9nNxP/ZzMH/vayd8YJrV3cAAAAA////AQAAAABNLg8hd1hCUXZbR1Z2WERWdltEVnZbRFZ2W0RWdltEVnZbRFZ2W0RWdltEVnZbRFZ2W0RWdltEVnZbRFZ2W0RWdltEVnZbRFZ2W0RWdltEVnZbRFZzVUFWcFU+VnZYRFZ2W0RWdltHVndYQlFNLg8hAAAAAP///wH9AAC/+gAAX/oAAF/6AABfwQAAg3/wD/7AAAADAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAAAABQAAAAg=='

# ######################################################################
#                           END OF EDIT ME
# ######################################################################


# ======================================================================
#  LANGUE INTEGREE (francais, qui sert aussi de secours ; les autres sont dans lang)
# ======================================================================
$BuiltinLang = [ordered]@{}

$BuiltinLang['fr'] = @'
{
  "_name": "Français",
  "continuer": "Continuer",
  "avertissement_etape": "Avertissement sur l'étape : {0}",
  "avertissement_redemarrage": "Continuer passera au redémarrage demandé par cette étape.",
  "choix_continuer": "continuer",
  "choix_relancer": "relancer",
  "choix_arreter": "arrêter",
  "log_choix": "Choix après l'avertissement : {0}.",
  "consigne_choix": "En attente de votre choix.",
  "id_voir": "Voir",
  "log_depot": "Dossier scripts récupéré depuis {0} : {1} ajouté(s), {2} modifié(s), {3} retiré(s).",
  "certificat_question": "Le certificat HTTPS de {0} n'est pas reconnu par ce PC. C'est normal si le PC n'est pas encore dans le domaine.\n\nTélécharger le logiciel sans vérifier le certificat ?",
  "log_certificat_accepte": "Certificat de {0} non reconnu, téléchargement accepté par {1} pour cette ouverture. Empreinte : {2}",
  "log_certificat_refuse": "Certificat de {0} non reconnu, téléchargement refusé.",
  "log_depot_a_jour": "Dossier scripts déjà à jour avec {0}.",
  "log_depot_absent": "Dépôt injoignable : {0}. Les étapes déjà présentes sont utilisées. {1}",
  "log_depot_version": "Le dépôt contient une autre version du programme : {0}",
  "depot_attente": "Récupération des étapes...",
  "depot_sans_scripts": "Le dépôt ne contient pas le dossier scripts.",
  "depot_requis": "Impossible de récupérer les étapes depuis {0}. Vérifiez la connexion, puis relancez le programme.\n\n{1}",
  "log_depot_occupe": "Dossier scripts non mis à jour : une préparation est en cours dans une autre session.",
  "depot_trop_long": "Le téléchargement a pris plus de 10 minutes.",
  "log_ressource_garde": "{0} est différent sur ce PC : il est gardé.",
  "log_ressource_echec": "{0} n'a pas pu être copié, nouvel essai au prochain lancement. {1}",
  "ressource_copie": "Copie de {0}...",
  "log_softwares_deplace": "L'ancien dossier softwares est maintenant dans InstallationPCData\\software.",
  "log_softwares_reste": "softwares\\{0} existe en deux versions : l'ancienne est restée dans softwares, à trier à la main.",
  "forcer": "Forcer l'étape...",
  "abandonner": "Abandonner...",
  "danger_titre": "Attention",
  "danger_compris": "J'ai compris les conséquences",
  "danger_continuer": "Continuer quand même",
  "danger_session": "MAUVAISE SESSION",
  "session_confirmer": "La phase {0} est prévue pour la session : {1}.\nVous êtes connecté avec {2}.\n\nLes étapes peuvent échouer ou modifier le mauvais compte.",
  "force_titre": "FORCER UNE ÉTAPE",
  "force_etape": "Phase {0} : {1}",
  "force_explication": "Exécuter seule : lance cette étape maintenant, puis s'arrête.\nMarquer comme faite : ne lance rien, la suite considérera l'étape comme faite.",
  "force_executer": "Exécuter seule",
  "force_marquer": "Marquer comme faite",
  "force_redemarrage": "L'étape a été lancée seule : la préparation ne reprendra pas toute seule.",
  "force_reprise": "L'étape n'est pas finie. Elle a été lancée seule : relancez-la à la main après le redémarrage.",
  "risque_deja_faite": "Cette étape est déjà terminée, la relancer peut défaire ou doubler son travail.",
  "risque_phase_passee": "La phase {0} est déjà terminée.",
  "risque_phase_avance": "La phase en cours est la phase {0}, cette étape est en avance.",
  "risque_avant": "Étapes précédentes pas encore faites : {0}.",
  "risque_session": "Mauvaise session : prévue pour {0}, vous êtes {1}.",
  "risque_redemarrage": "Un redémarrage est en attente.",
  "statut_forcee": "Marquée faite",
  "suffixe_forcee": "(forcée)",
  "consigne_forcee": "ÉTAPE FORCÉE, hors progression : phase {0}, {1}",
  "consigne_abandon": "Abandon en cours, arrêt de l'étape...",
  "consigne_abandonnee": "Préparation abandonnée. Reprendre propose de continuer à l'étape interrompue ou de repartir de zéro.",
  "abandon_titre": "ABANDONNER LA PRÉPARATION",
  "abandon_encours": "UNE ÉTAPE EST EN COURS : son script sera tué.",
  "abandon_texte": "Seront retirés : les identifiants enregistrés, le raccourci du Bureau public et la tâche planifiée.\nL'avancement est gardé : vous pourrez reprendre au début de l'étape interrompue ou repartir de zéro.\n\nCE QUI A DÉJÀ ÉTÉ FAIT SUR LE PC N'EST PAS ANNULÉ : le poste peut rester à moitié préparé.",
  "abandon_confirmer": "Abandonner",
  "abandon_fini": "Préparation abandonnée, avancement gardé. Vous pouvez reprendre maintenant ou fermer le programme et reprendre plus tard. Les journaux sont dans {0}.",
  "reprise_abandon_titre": "Reprendre la préparation",
  "reprise_abandon_etape": "Cette préparation a été abandonnée pendant la phase {0}.\nÉtape à reprendre depuis son début : {1} ({2}).",
  "reprise_abandon_phase": "Cette préparation a été abandonnée à la fin de la phase {0}.",
  "reprise_abandon_aide": "Les étapes déjà terminées ne sont pas refaites. Repartir de zéro recommence à la phase 1 et garde une copie de l'avancement.",
  "repartir_zero": "Repartir de zéro",
  "log_reprise_abandon": "Reprise après abandon : phase {0}, étape {1}.",
  "abandon_partiel": "L'abandon est incomplet :",
  "forcer_titre": "PASSER À LA PHASE {0}",
  "forcer_confirmer": "La phase {0} deviendra la phase en cours, sans vérifier ce qui a été fait avant.\nChoisir la phase 4 efface les identifiants enregistrés.",
  "effacer_titre": "REVENIR À LA PHASE 1",
  "effacer_confirmer": "L'avancement et les identifiants enregistrés seront effacés.\n\nCe qui a déjà été fait sur le PC n'est pas annulé.",
  "id_non_effaces": "Les identifiants n'ont pas pu être effacés : {0}",
  "log_force_execution": "=== ÉTAPE FORCÉE : {0} (phase {1}) par {2} ===",
  "log_abandon": "=== PRÉPARATION ABANDONNÉE par {0} ===",
  "log_acces_retire": "Raccourci du Bureau public et tâche planifiée retirés.",
  "acces_echec": "Raccourci ou tâche planifiée non retiré : {0}",
  "titre_utilisateur": "Configurer mon poste",
  "app_title_utilisateur": "Configurer mon poste",
  "deja_en_cours_utilisateur": "La configuration est déjà ouverte.",
  "aucune_etape_utilisateur": "Aucune étape n'est disponible sur ce poste.",
  "phase_finie_utilisateur": "Configuration terminée.",
  "phase_finie_alertes_utilisateur": "Configuration terminée, {0} étape(s) à vérifier. Cliquez sur leur image pour voir pourquoi.",
  "force_etape_utilisateur": "{1}",
  "log_phase_debut_utilisateur": "=== Mode utilisateur, session {1}, version {2} ===",
  "log_phase_fin_utilisateur": "=== Mode utilisateur terminé, {1} étape(s) à vérifier ===",
  "log_relance_utilisateur": "=== Relance : {0} par {2} ===",
  "log_choix_auto_utilisateur": "Pas de réponse, la configuration continue.",
  "poste_bonjour": "Bonjour ! Où travaillez-vous ?",
  "poste_societe_aide": "Cliquez sur votre société pour commencer.",
  "poste_changer": "Changer de société",
  "poste_tuiles_aide": "Cliquez sur ce que vous voulez configurer.",
  "poste_tout_fait": "Tout est fait. Cliquez sur une image pour la refaire.",
  "poste_autres": "Autres",
  "poste_fait": "Fait",
  "poste_afaire": "À faire",
  "poste_pasbesoin": "Pas besoin",
  "poste_arevoir": "À revoir",
  "poste_encours": "En cours",
  "poste_progres": "{0} sur {1} terminés",
  "poste_suite": "Me guider",
  "poste_tout": "Tout lancer",
  "poste_etape": "Étape {0} sur {1}",
  "poste_configurer": "Configurer",
  "poste_passer": "Je n'en ai pas besoin",
  "poste_refaire": "Refaire",
  "poste_reessayer": "Réessayer",
  "poste_continuer": "Continuer",
  "poste_voir": "Voir tout",
  "poste_repondre": "C'est parti. Si une fenêtre s'ouvre, répondez-y.",
  "poste_lancement": "Lancement en cours...",
  "poste_clair": "Passer en clair",
  "poste_sombre": "Passer en sombre",
  "app_title": "Installation PC - préparation des postes",
  "info_session": "Poste : {0}   |   Session : {1}   |   Administrateur : {2}   |   v{3}",
  "phase": "Phase {0}",
  "phase_faite": "terminée",
  "phase_courante": "en cours",
  "phase_avenir": "à venir",
  "phase_sautee": "sautée",
  "session_libre": "Tout administrateur",
  "saut_titre": "Sauter la phase {0}",
  "saut_action": "Sauter la phase",
  "saut_etapes": "Ces étapes ne seront pas faites : {0}.",
  "saut_risque_1": "- Nom du PC, pilotes et mises à jour Windows restent tels quels.\n- Le compte Administrateur n'est pas préparé et sa session ne s'ouvrira pas toute seule. La phase 2 se fait pourtant dans cette session : il faudra l'ouvrir à la main.",
  "saut_risque_2": "- Le PC n'est pas mis dans le domaine et la session temporaire n'est pas supprimée.\n- Les phases 3 et 4 se feront dans une session administrateur, locale ou du domaine.",
  "saut_risque_3": "- Pas de logiciels ni de réglages Windows installés par cette phase.\n- Les mots de passe enregistrés sont effacés dès que les phases 1 et 2 sont finies ou sautées.",
  "saut_risque_4": "- Les futurs utilisateurs du PC n'auront pas ces réglages.\n- Le contrôle final et le compte rendu se font quand même.",
  "saut_aide": "Les cases des étapes ne changent pas. Vous pouvez recocher la phase tant que la suivante n'a pas commencé.",
  "saut_verrou": "La phase {0} est commencée, terminée ou dépassée : sa case ne change plus. Ses étapes peuvent toujours être relancées une par une.",
  "log_phase_sautee": "Phase {0} décochée par {1} : elle sera sautée.",
  "log_phase_cochee": "Phase {0} recochée par {1}.",
  "log_obligatoire": "Phase {1} sautée, mais cette étape reste nécessaire : {0}",
  "consigne_controle": "Il reste le contrôle final. Cliquez sur Démarrer ou Reprendre.",
  "controle_fini": "Contrôle final terminé, {0} étape(s) à vérifier.",
  "session_1": "Session temporaire",
  "session_2": "Administrateur local",
  "session_3": "Administrateur du domaine",
  "session_4": "Administrateur du domaine",
  "statut_attente": "En attente",
  "statut_encours": "En cours",
  "statut_ok": "OK",
  "statut_avertissement": "Attention",
  "statut_erreur": "ERREUR",
  "statut_ignoree": "Ignorée",
  "statut_interrompue": "Interrompue",
  "statut_reprise": "À reprendre",
  "demarrer": "Démarrer",
  "reprendre": "Reprendre",
  "pause": "Pause",
  "arreter": "Arrêter",
  "statut_decochee": "Non cochée",
  "statut_autre_windows": "Autre Windows",
  "log_cochee": "Étape cochée par {0}.",
  "log_decochee": "Étape décochée par {0}.",
  "log_decochees": "Phase {0} close sans ces étapes décochées : {1}",
  "decochees_question": "Phase {0} : toutes les étapes cochées sont faites.\nÉtapes décochées, pas faites : {1}\n\nTerminer la phase sans elles ?",
  "consigne_decochees": "Phase {0} : étapes cochées terminées. Cochez-en d'autres, ou cliquez sur Reprendre pour terminer la phase.",
  "consigne_relance": "Relance d'une étape seule : phase {0}, {1}",
  "relance_titre": "RELANCER UNE ÉTAPE",
  "relance_coupure": "L'ÉTAPE EN COURS SERA COUPÉE",
  "relance_risques": "Étape coupée : {0}\nÉtape relancée : {1}\n\n-  Son script et les programmes qu'il a lancés sont tués immédiatement.\n-  Une installation de pilotes, de mises à jour Windows ou de logiciels peut s'arrêter au milieu et laisser le PC instable.\n-  Ce qui est déjà fait n'est pas annulé. L'étape coupée recommencera depuis son début.",
  "relance_arreter": "Couper et relancer",
  "relance_question": "Étape à relancer : {0}\nÉtape en cours : {1}\n\nMaintenant : l'étape en cours est arrêtée, puis reprise depuis son début après la relance.",
  "relance_apres": "Après l'étape en cours",
  "relance_maintenant": "Maintenant",
  "log_relance": "=== Relance : {0} (phase {1}) par {2} ===",
  "log_relance_demandee": "Relance demandée : {0}",
  "opt_auto": "Mode automatique : continuer seul si rien de grave",
  "auto_dans": "Continue seul dans {0} s. Cliquer dans le texte pour arrêter le compte à rebours.",
  "auto_arrete": "Compte à rebours arrêté, en attente de votre choix.",
  "log_choix_auto": "Mode automatique : pas de réponse, la préparation continue.",
  "log_question": "Questions de l'étape : {0}",
  "consigne_questions": "Questions avant de commencer : {0}. Répondez dans la fenêtre de l'étape, rien ne démarre avant la fin des questions.",
  "question_sans_reponse": "La question de l'étape « {0} » est restée sans réponse : rien n'a démarré.\n\nLes réponses déjà données sont gardées. Cliquez sur Démarrer ou Reprendre pour continuer.",
  "question_echec": "Les questions de l'étape « {0} » n'ont pas pu être posées : rien n'a démarré.\n\n{1}",
  "relancer": "Relancer l'étape",
  "ignorer": "Ignorer l'étape",
  "journal": "Journal",
  "journaux": "Journaux",
  "plus_tard": "Plus tard",
  "redemarrer": "Redémarrer",
  "appliquer": "Appliquer",
  "tout_effacer": "Tout effacer",
  "progression": "{0} / {1} étapes",
  "progression_etape": "{0} ({1})",
  "consigne_prete": "Phase {0} prête. Cliquez sur Démarrer ou Reprendre.",
  "consigne_encours": "Phase {0} en cours. Ne pas éteindre le poste.",
  "consigne_pause": "Pause demandée : arrêt à la fin de l'étape en cours.",
  "consigne_session": "La phase {0} se fait dans une autre session : {1}.",
  "consigne_erreur": "Bloqué à l'étape : {0}. Relancez-la ou ignorez-la.",
  "consigne_terminee": "Le poste est prêt.",
  "compte_rendu_question": "Ouvrir le compte rendu de ce PC ?",
  "droits_requis": "Il faut un compte administrateur pour cette opération.",
  "deja_en_cours": "La préparation tourne déjà sur ce poste.",
  "aucune_etape": "Aucun script trouvé dans InstallationPCData\\scripts\\phase{0}.",
  "avertissement_titre": "Avertissement",
  "blocage_titre": "Erreur bloquante",
  "blocage_etape": "Étape en échec : {0}",
  "redemarrage_titre": "Redémarrage",
  "redemarrage_texte": "Le poste doit redémarrer pour continuer la préparation.",
  "redemarrage_reprise": "Rouvrez la même session : la préparation reprendra toute seule.",
  "redemarrage_attente": "Un redémarrage est nécessaire avant de continuer.",
  "redemarrage_dans": "Redémarrage automatique dans {0} s",
  "phase_finie": "Phase {0} terminée, {1} étape(s) à vérifier.",
  "phase_suivante": "Phase {0} : ouvrez la session \"{1}\".",
  "deconnexion_question": "Fermer la session maintenant ?",
  "arreter_confirmer": "Arrêter l'étape en cours ? Son script sera tué.",
  "arreter_confirmer_utilisateur": "Arrêter cette étape ? Vous pourrez la refaire plus tard.",
  "fermer_confirmer": "Une étape est en cours. L'arrêter et fermer ?",
  "poste_absent": "Le programme n'est pas installé sur ce PC pour le moment. Contactez le service informatique.",
  "poste_reset_aide": "Recommencer « Configurer mon poste » depuis le début, comme la première fois.",
  "poste_reset_confirmer": "Tout recommencer ?\n\nVotre avancement et vos choix dans « Configurer mon poste » seront effacés. Ce qui est déjà configuré sur le PC reste en place.",
  "reset_choix": "Que voulez-vous remettre à zéro ?",
  "reset_choix_programme": "Tout le programme sur ce PC, puis nouvelle installation.",
  "reset_choix_tous": "Tous les utilisateurs",
  "reset_choix_aide": "Leur avancement dans « Configurer mon poste ».",
  "reset_jamais": "{0}  (jamais ouvert)",
  "reset_titre_comptes": "RESET DES UTILISATEURS",
  "reset_texte_comptes": "« Configurer mon poste » repartira de zéro, à sa prochaine ouverture, pour :",
  "reset_texte_reste": "CE QUI A DÉJÀ ÉTÉ FAIT SUR LE PC N'EST PAS ANNULÉ : nom, comptes, domaine, logiciels et réglages de Windows restent.",
  "reset_comptes_fait": "C'est noté. Pour ces utilisateurs, « Configurer mon poste » repartira de zéro à sa prochaine ouverture. S'il est ouvert en ce moment, il faut le fermer et le rouvrir.",
  "log_reset_comptes": "Reset de « Configurer mon poste » demandé pour : {0}.",
  "reset_bouton": "Reset complet",
  "reset_titre": "RESET COMPLET DU PROGRAMME",
  "reset_recherche": "Recherche d'une mise à jour...",
  "reset_ouvert": "Le programme est aussi ouvert ailleurs sur ce PC : autre session, « Configurer mon poste » ou mise à jour en cours. Fermez-le, puis recommencez. Rien n'a été effacé.",
  "reset_maj": "La version {0} est disponible, ce PC a la {1}.\n\nL'installer avant le reset ? Le programme repartira alors avec la version {0}.",
  "reset_maj_oui": "Installer la {0}",
  "reset_maj_non": "Garder la {0}",
  "reset_maj_echec": "Impossible de rechercher une mise à jour : {0}\n\nContinuer le reset avec la version actuelle ?",
  "reset_maj_ratee": "La mise à jour a échoué, le reset est annulé et rien n'a été effacé : {0}",
  "reset_texte": "Le programme sera remis à neuf sur ce PC, puis sa fenêtre d'installation s'ouvrira (version {0}).\n\nSeront effacés : le dossier InstallationPCData en entier (avancement, réponses, journaux, compte rendu, identifiants, options) et les tâches planifiées. Les raccourcis du menu Démarrer et du Bureau restent.",
  "reset_perso": "Ces fichiers ajoutés ou modifiés sur ce PC seront perdus. Pour les garder, copiez-les ailleurs avant :",
  "reset_suite": "... et {0} autres",
  "reset_impossible": "Le reset n'a pas pu commencer, rien n'a été effacé. Un fichier ou une fenêtre de l'Explorateur est peut-être ouvert dans InstallationPCData.\n\n{0}",
  "reset_partiel": "Le reset est fait, mais ceci n'a pas pu être effacé :",
  "options_titre": "Options de préparation",
  "opt_reprise": "Reprendre à l'ouverture de session",
  "opt_redemarrage": "Redémarrer après un compte à rebours",
  "opt_popup": "S'arrêter à chaque avertissement pour choisir",
  "opt_detaille": "Afficher les lignes DEBUG",
  "opt_delai": "Délai avant redémarrage",
  "opt_sonnerie": "Sonnerie",
  "opt_verrouillage": "Écran de verrouillage",
  "verrouillage_defaut": "Par défaut ({0})",
  "verrouillage_aucun": "Aucun",
  "ecouter": "Écouter",
  "son_couper": "Couper le son",
  "son_remettre": "Remettre le son",
  "son_volume": "Volume de la sonnerie : {0} %",
  "son_alarme": "Alarme {0}",
  "son_ring": "Sonnerie {0}",
  "forcer_phase": "Phase en cours",
  "poste_confirmer": "Préparer ce poste ({0}) ?\n\nLe programme sera installé dans le dossier ci-dessous, qui passera en lecture seule pour les utilisateurs. Une tâche planifiée l'ouvrira à chaque ouverture de session d'un administrateur, jusqu'à la fin de la préparation.",
  "dossier_label": "Dossier d'installation",
  "dossier_defaut": "Dossier par défaut",
  "dossier_different": "Changer le dossier fait que ce PC n'aura pas la même configuration que les autres PC.\nDossier par défaut : {0}",
  "dossier_confirmer": "Ce PC n'aura pas la même configuration que les autres PC.\n\nDossier choisi : {0}\nDossier par défaut : {1}\n\nInstaller quand même dans ce dossier ?",
  "dossier_invalide": "Ce chemin n'est pas valable. Il doit être complet, par exemple D:\\Outils\\InstallationPC, sans caractère spécial, et faire moins de 100 caractères.",
  "dossier_reseau": "Un dossier du réseau n'est pas accepté : le programme doit rester accessible après chaque redémarrage.",
  "dossier_disque_absent": "Ce disque n'existe pas sur ce PC, ou n'est pas prêt.",
  "dossier_externe": "Une clé ou un disque USB n'est pas accepté : le programme doit rester sur le PC.",
  "dossier_format": "Ce disque n'est pas en NTFS : le dossier ne pourrait pas être protégé.",
  "dossier_interdit": "Ce dossier n'est pas accepté : il appartient à Windows ou à un utilisateur, ou c'est un lien vers un autre dossier.",
  "dossier_occupe": "Ce dossier contient déjà d'autres fichiers, qui deviendraient en lecture seule. Choisissez un sous-dossier, par exemple InstallationPC.",
  "tache_reprise": "Ouvre InstallationPC quand un administrateur ouvre une session, jusqu'à la fin de la préparation du PC. Retirée automatiquement ensuite.",
  "tache_maj": "Met à jour InstallationPC, ses scripts et ses ressources depuis le dépôt. Démarrée par « Configurer mon poste », sans droits administrateur.",
  "maj_recherche": "Recherche de mises à jour...",
  "log_silencieux_installe": "Déploiement silencieux : version {0} installée dans {1}.",
  "log_silencieux_ok": "Déploiement silencieux : version {0}, raccourcis et tâche vérifiés.",
  "log_silencieux_prepa": "Déploiement silencieux : préparation en cours, rien n'a été changé.",
  "log_silencieux_ecarte": "Déploiement silencieux : dossier déjà présent, renommé en {0}.",
  "log_silencieux_echec": "Déploiement silencieux : {0}",
  "log_maj_programme": "Programme mis à jour : {0} vers {1}.",
  "log_maj_echec": "Programme non mis à jour, la version présente est gardée : {0}",
  "log_droits_parents": "Droits du dossier parent pas remis : {0}",
  "log_maj_occupee": "Une mise à jour est déjà en cours, les scripts présents sont utilisés.",
  "poste_echec": "L'installation sur le poste est incomplète, la reprise automatique peut ne pas marcher : {0}",
  "copier_local": "Copiez d'abord le dossier sur le poste ou sur une clé USB : le réseau n'est pas accessible avec les droits administrateur.",
  "etat_illisible": "Le fichier d'avancement est illisible : {0}",
  "moteur_echec": "Erreur interne, exécution arrêtée : {0}",
  "msg_interrompue": "Étape arrêtée avant la fin.",
  "msg_code": "Le script s'est terminé avec le code {0}.",
  "msg_delai": "Délai dépassé, le script a été arrêté.",
  "msg_essais": "Déjà {0} essais sans aller au bout.",
  "msg_manuel": "Modifié à la main par {0}.",
  "log_phase_debut": "=== Phase {0}, session {1}, version {2} ===",
  "annuler": "Annuler",
  "enregistrer": "Enregistrer",
  "id_titre": "Identifiants",
  "id_motif": "Ils serviront à toutes les étapes, puis seront effacés à la fin de la phase 3. Rien ne démarre avant votre clic sur Démarrer.",
  "id_modifier": "Un mot de passe laissé vide garde celui déjà enregistré.",
  "id_refuse": "Mot de passe refusé : {0}. Vérifiez-le avant de réessayer, le compte pourrait se verrouiller.",
  "id_local": "Compte Administrateur local (mot de passe à appliquer)",
  "id_domaine": "Compte administrateur du domaine",
  "id_compte": "Utilisateur",
  "id_mdp": "Mot de passe",
  "id_confirmer": "Confirmer",
  "id_vide": "Le mot de passe est obligatoire.",
  "id_differents": "Les deux mots de passe sont différents.",
  "id_nom_domaine": "Domaine",
  "id_format_domaine": "Domaine absent ou invalide. Exemple : exemple.local",
  "id_format_compte": "Utilisateur : le nom seul, sans domaine, sans \\ ni @.",
  "id_autre_compte": "Utiliser un autre compte",
  "danger_compte": "AUTRE COMPTE DU DOMAINE",
  "autre_compte_risques": "Compte saisi jusqu'ici : {0}\nNouveau compte : {1}\n\n-  Il doit avoir les mêmes droits : administrateur du PC, et droit de joindre des PC au domaine.\n-  Si le PC doit rejoindre à nouveau le domaine sous le même nom, le domaine peut refuser de reprendre un compte d'ordinateur créé par un autre utilisateur.\n-  Les réglages personnels déjà faits restent dans le profil de l'ancien compte.\n-  Pour les phases 3 et 4, ouvrez la session Windows avec le nouveau compte.",
  "autre_session_risques": "Session utilisée jusqu'ici : {0}\nSession actuelle : {1}\n\n-  Les étapes terminées ne sont pas refaites : leurs réglages personnels sont dans le profil de l'ancien compte, pas dans celui-ci.\n-  L'ancien profil reste sur le PC.\n-  Les étapes suivantes tourneront avec les droits de la session actuelle.",
  "log_autre_compte": "=== AUTRE COMPTE : {0} remplacé par {1}, choix de {2} ===",
  "id_requis": "Les identifiants sont nécessaires pour démarrer.",
  "id_inutiles": "Les identifiants ne servent plus en phase 4 et ont été effacés.",
  "msg_refus": "Identifiant refusé.",
  "log_id_saisis": "Identifiants enregistrés par {0}.",
  "log_id_effaces": "Identifiants effacés.",
  "log_phase_fin": "=== Phase {0} terminée, {1} étape(s) à vérifier ===",
  "log_etape_debut": "Début : {0} (essai {1})",
  "log_etape_fin": "Fin : {0} - {1} ({2} s, code {3})",
  "log_coupure": "L'étape {0} avait été coupée, elle est relancée.",
  "log_pause": "Pause.",
  "log_redemarrage": "Redémarrage du poste.",
  "log_deconnexion": "Fermeture de la session.",
  "log_session_forcee": "Phase {0} lancée volontairement avec {1}.",
  "log_manuel": "Étape {0} passée à la main : {1}.",
  "log_phase_forcee": "Phase {0} choisie à la main.",
  "log_effacer": "Avancement remis à zéro.",
  "settings": "Paramètres",
  "close": "Fermer",
  "ok": "OK",
  "yes": "Oui",
  "no": "Non",
  "browse": "Parcourir...",
  "open_folder": "Ouvrir le dossier",
  "tray_show": "Afficher la fenêtre",
  "tray_quit": "Quitter",
  "first_title": "Premier lancement",
  "first_intro": "Choisissez l'emplacement du programme et son comportement.",
  "first_folder": "Dossier d'installation",
  "lbl_language": "Langue",
  "lbl_theme": "Thème",
  "opt_startmenu": "Raccourci dans le menu Démarrer",
  "opt_tray": "Réduire dans la zone de notification",
  "opt_delete_old": "Supprimer l'ancien fichier après la copie",
  "btn_install": "Installer dans ce dossier",
  "btn_stay": "Rester dans le dossier actuel",
  "risky_warning": "Attention : ce dossier est déconseillé pour un programme.",
  "risky_confirm": "Ce dossier est déconseillé. Voulez-vous continuer ?",
  "exists_confirm": "Le programme existe déjà dans ce dossier. Le remplacer ?",
  "install_failed": "L'installation a échoué : {0}",
  "action_failed": "L'opération a échoué : {0}",
  "settings_title": "Paramètres",
  "updates": "Mises à jour",
  "upd_author": "Auteur : {0}",
  "upd_kind_script": "Type : script (.ps1)",
  "upd_kind_exe": "Type : programme (.exe)",
  "upd_startup": "Rechercher les mises à jour au démarrage",
  "upd_check": "Rechercher",
  "upd_manual": "Mise à jour manuelle",
  "upd_ask": "La version {0} est disponible. Mettre à jour automatiquement ?",
  "upd_latest": "Vous avez déjà la dernière version.",
  "upd_error": "Impossible de rechercher les mises à jour : {0}",
  "upd_downloading": "Téléchargement de la mise à jour...",
  "upd_failed": "La mise à jour a échoué : {0}",
  "upd_done": "Le programme a été mis à jour en version {0}.",
  "upd_no_asset": "La publication ne contient aucun fichier nommé {0}.",
  "upd_bad_link": "Le lien de téléchargement ne vient pas du dépôt.",
  "upd_bad_hash": "La somme de contrôle ne correspond pas.",
  "upd_bad_file": "Le fichier téléchargé n'est pas valide.",
  "icon_warning": "Impossible de charger l'{0} : {1} L'icône par défaut est utilisée.",
  "icon_app": "icône de l'application",
  "icon_tray": "icône de notification",
  "icon_not_base64": "le texte n'est pas du base64 valide.",
  "icon_is_png": "c'est une image PNG, un fichier .ico est requis.",
  "icon_unreadable": "l'icône est illisible.",
  "refresh": "Actualiser la liste",
  "dl_running": "Téléchargement...",
  "dl_failed": "Le téléchargement a échoué : {0}"
}
'@

# ======================================================================
#  BUILT-IN THEME (dark only; other themes come from the GitHub repo)
# ======================================================================
$BuiltinTheme = [ordered]@{}

$BuiltinTheme['dark'] = @'
{
  "_name": "Dark",
  "Back": "#1E1E1E",
  "Panel": "#252526",
  "Control": "#333337",
  "ControlHover": "#3E3E44",
  "Text": "#F1F1F1",
  "Muted": "#A0A0A0",
  "Accent": "#0A64AD",
  "AccentText": "#FFFFFF",
  "Border": "#4A4A50",
  "Warning": "#FF6B6B",
  "Caution": "#E5B454",
  "Success": "#5CC98A",
  "DarkTitleBar": true,
  "FontName": "Segoe UI",
  "FontSize": 9.5
}
'@


# ######################################################################
#                              FRAMEWORK
# ######################################################################

# ---------------------------------------------------------------- Host
$ProcessPath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
$IsExe = @('powershell', 'pwsh', 'powershell_ise') -notcontains [System.IO.Path]::GetFileNameWithoutExtension($ProcessPath)
$IsIse = $Host.Name -like '*ISE*'
if ($IsExe) { $SelfPath = $ProcessPath } else { $SelfPath = $PSCommandPath }
if (-not $SelfPath) { $SelfPath = Join-Path (Get-Location).Path "$AppName.ps1" }   # unsaved script
$PowerShellExe = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"

# Command line arguments used to start a .ps1 copy of the app
function Get-ScriptArguments([string]$Path) {
    '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -STA -File "{0}" -Relaunched' -f $Path
}

# Start a copy of the app (.ps1 or .exe)
function Start-App([string]$Path, [switch]$AfterUpdate) {
    $extra = ''
    if ($AfterUpdate) { $extra = '-Updated' }
    $dir = Split-Path -Parent $Path
    if ([System.IO.Path]::GetExtension($Path) -eq '.ps1') {
        Start-Process -FilePath $PowerShellExe -ArgumentList "$(Get-ScriptArguments $Path) $extra" -WorkingDirectory $dir -WindowStyle Hidden
    } elseif ($extra) {
        Start-Process -FilePath $Path -ArgumentList $extra -WorkingDirectory $dir
    } else {
        Start-Process -FilePath $Path -WorkingDirectory $dir
    }
}

# Relaunch once without a visible console
if (-not $Relaunched -and -not $IsIse -and -not $IsExe) {
    # Droits administrateur demandes ici, depuis la fenetre visible : demandes par une fenetre cachee, l'UAC peut rester dans la barre des taches.
    # Depuis un lecteur reseau, le programme affiche un message plus loin.
    $admin = (New-Object System.Security.Principal.WindowsPrincipal ([System.Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin -and -not $Utilisateur -and -not $SelfPath.StartsWith('\\') -and ([System.IO.DriveInfo][System.IO.Path]::GetPathRoot($SelfPath)).DriveType -ne 'Network') {
        $options = "$(Get-ScriptArguments $SelfPath) $(if ($Updated) { '-Updated' })".Trim()
        try { Start-Process -FilePath $PowerShellExe -ArgumentList $options -Verb RunAs -WindowStyle Hidden -ErrorAction Stop }
        catch {
            Write-Host "InstallationPC n'a pas pu s'ouvrir en administrateur : $($_.Exception.Message)" -ForegroundColor Red
            $null = Read-Host 'Entree pour fermer'
        }
        exit
    }
    Start-App -Path $SelfPath -AfterUpdate:$Updated
    exit
}

# ---------------------------------------------------------------- Assemblies and native helpers
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

if (-not ('TemplateNative' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class TemplateNative {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int cmd);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hWnd, int attr, ref int value, int size);
    [DllImport("kernel32.dll")] public static extern bool SetProcessWorkingSetSize(IntPtr process, IntPtr min, IntPtr max);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string appId);
}
'@
}

[void][TemplateNative]::SetProcessDPIAware()
[void][TemplateNative]::SetCurrentProcessExplicitAppUserModelID($AppName)   # own taskbar icon for .ps1
[System.Windows.Forms.Application]::EnableVisualStyles()
try { [System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false) } catch { }

$graphics = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
$DpiScale = $graphics.DpiX / 96.0
$graphics.Dispose()

# Scale a 96-DPI value to the system DPI
function S([double]$Value) { [int][math]::Round($Value * $DpiScale) }

# Load a rarely used assembly on first use only
$script:LoadedAssemblies = @{}
function Import-LazyAssembly([string]$Name) {
    if (-not $script:LoadedAssemblies[$Name]) {
        Add-Type -AssemblyName $Name
        $script:LoadedAssemblies[$Name] = $true
    }
}

function Invoke-TrimMemory {
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    [GC]::Collect()
    $process = [System.Diagnostics.Process]::GetCurrentProcess()
    [void][TemplateNative]::SetProcessWorkingSetSize($process.Handle, [IntPtr](-1), [IntPtr](-1))
    $process.Dispose()
}
Set-Alias -Name TrimMemory -Value Invoke-TrimMemory

# Run a script block once after a delay
function Start-Delayed([int]$Milliseconds, [scriptblock]$Action) {
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = $Milliseconds
    $timer.Tag = $Action
    $timer.Add_Tick({ $this.Stop(); $todo = $this.Tag; $this.Dispose(); & $todo })
    $timer.Start()
}

# Periodic timers: register them here so they slow down while the window is hidden
$script:AppTimers = New-Object System.Collections.Generic.List[object]
function Register-AppTimer([int]$ActiveMs, [int]$HiddenMs, [scriptblock]$OnTick) {
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = $ActiveMs
    $timer.Tag = @{ Active = $ActiveMs; Hidden = $HiddenMs }
    $timer.Add_Tick($OnTick)
    $timer.Start()
    $script:AppTimers.Add($timer)
    return $timer
}

function Set-TimerPace([bool]$Hidden) {
    foreach ($timer in $script:AppTimers) {
        if ($Hidden) { $timer.Interval = $timer.Tag.Hidden } else { $timer.Interval = $timer.Tag.Active }
    }
}

# ---------------------------------------------------------------- Files and data folder
$Utf8 = New-Object System.Text.UTF8Encoding($false)

function Read-Json([string]$Path) {
    [System.IO.File]::ReadAllText($Path, $Utf8) | ConvertFrom-Json
}

function Write-TextFile([string]$Path, [string]$Text) {
    [System.IO.File]::WriteAllText($Path, $Text, $Utf8)
}

function Get-Sha256([string]$Path) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $stream = [System.IO.File]::OpenRead($Path)
    try { ([BitConverter]::ToString($sha.ComputeHash($stream))) -replace '-', '' }
    finally { $stream.Dispose(); $sha.Dispose() }
}

function Set-DataDir([string]$ProgramDir) {
    $script:DataDir    = Join-Path $ProgramDir $DataFolderName
    $script:ConfigPath = Join-Path $script:DataDir 'config.json'
    $script:IconPath   = Join-Path $script:DataDir "$AppName.ico"
    $script:CleanupPath = Join-Path $script:DataDir 'cleanup.json'
    $script:RemotePath  = Join-Path $script:DataDir 'remote.json'
}

# Original copy of a shipped file, kept to tell user edits from old defaults
function Get-ResourcePath([string]$Folder, [string]$Code, [switch]$Base) {
    $dir = Join-Path $script:DataDir $Folder
    if ($Base) { $dir = Join-Path $dir '.base' }
    Join-Path $dir "$Code.json"
}

function ConvertTo-JsonText($Object) {
    # PowerShell 5.1 escapes ' & < > : restore them so the file stays easy to edit
    $json = $Object | ConvertTo-Json
    [regex]::Replace($json, '(?<!\\)((?:\\\\)*)\\u00(27|26|3c|3e)', {
        param($m) $m.Groups[1].Value + [char][Convert]::ToInt32($m.Groups[2].Value, 16)
    })
}

# Install or update a file key by key: user edits are kept, untouched values follow the new version
function Update-ResourceFile([string]$Folder, [string]$Code, [string]$NewText) {
    $file = Get-ResourcePath $Folder $Code
    $baseFile = Get-ResourcePath $Folder $Code -Base
    [void][System.IO.Directory]::CreateDirectory((Split-Path -Parent $baseFile))
    $normal = { param($t) ([string]$t).Replace("`r`n", "`n").Trim() }
    $new = $NewText | ConvertFrom-Json

    $baseText = $null
    if (Test-Path -LiteralPath $baseFile) { $baseText = [System.IO.File]::ReadAllText($baseFile, $Utf8) }

    if (-not (Test-Path -LiteralPath $file)) {
        Write-TextFile $file $NewText
    } elseif ($null -eq $baseText -or (& $normal $baseText) -cne (& $normal $NewText)) {
        $currentText = [System.IO.File]::ReadAllText($file, $Utf8)
        if ($null -ne $baseText -and (& $normal $currentText) -ceq (& $normal $baseText)) {
            Write-TextFile $file $NewText   # never edited
        } else {
            try {
                $current = $currentText | ConvertFrom-Json
                $base = $null
                if ($baseText) { $base = $baseText | ConvertFrom-Json }
                $changed = $false
                foreach ($prop in $new.PSObject.Properties) {
                    $mine = $current.PSObject.Properties[$prop.Name]
                    if ($null -eq $mine) {
                        $current | Add-Member -MemberType NoteProperty -Name $prop.Name -Value $prop.Value
                        $changed = $true
                    } elseif ($base -and $base.PSObject.Properties[$prop.Name] -and
                              [string]$mine.Value -ceq [string]$base.PSObject.Properties[$prop.Name].Value -and
                              [string]$mine.Value -cne [string]$prop.Value) {
                        $mine.Value = $prop.Value
                        $changed = $true
                    }
                }
                if ($changed) { Write-TextFile $file (ConvertTo-JsonText $current) }
            } catch { return }   # corrupt user file: left untouched
        }
    }
    Write-TextFile $baseFile $NewText
}

# Create the data folders and the built-in files. User edits are never overwritten.
function Initialize-DataFiles {
    foreach ($set in @(@{ Folder = 'lang'; Data = $BuiltinLang }, @{ Folder = 'themes'; Data = $BuiltinTheme })) {
        [void][System.IO.Directory]::CreateDirectory((Join-Path $script:DataDir $set.Folder))
        foreach ($code in $set.Data.Keys) { Update-ResourceFile $set.Folder $code $set.Data[$code] }
    }
}

# Merge a JSON object over a base table; only valid values are taken
function Merge-Table($Base, $Json, [string]$DefaultName) {
    $table = @{}
    foreach ($key in $Base.Keys) { $table[$key] = $Base[$key] }
    $table['_name'] = $DefaultName
    foreach ($key in @($table.Keys)) {
        $prop = $Json.PSObject.Properties[$key]
        if ($null -eq $prop) { continue }
        $value = $prop.Value
        $valid = switch ($key) {
            'DarkTitleBar' { $value -is [bool] }
            'FontSize'     { ($value -is [int] -or $value -is [long] -or $value -is [double] -or $value -is [decimal]) -and $value -ge 7 -and $value -le 14 }
            default {
                if ($value -isnot [string] -or -not $value.Trim()) { $false }
                elseif ($Base[$key] -is [string] -and $Base[$key].StartsWith('#')) { $value -match '^#[0-9A-Fa-f]{6}$' }
                else { $true }
            }
        }
        if ($valid) { $table[$key] = $value }
    }
    return $table
}

function ConvertTo-Table($Json) {
    $table = @{}
    foreach ($prop in $Json.PSObject.Properties) { $table[$prop.Name] = $prop.Value }
    return $table
}

# Load every <data>\<folder>\*.json. $Fallback is the built-in entry used for missing keys.
function Import-Tables([string]$Folder, $Builtin, [string]$Fallback) {
    $base = ConvertTo-Table ($Builtin[$Fallback] | ConvertFrom-Json)
    $result = [ordered]@{}
    $path = Join-Path $script:DataDir $Folder
    if (Test-Path -LiteralPath $path) {
        foreach ($file in (Get-ChildItem -LiteralPath $path -Filter '*.json' -File | Sort-Object Name)) {
            try {
                $json = Read-Json $file.FullName
                if ($json -isnot [System.Management.Automation.PSCustomObject]) { continue }
                $code = $file.BaseName.ToLowerInvariant()
                $result[$code] = Merge-Table $base $json $code
            } catch { }   # corrupt file: ignored
        }
    }
    if ($result.Count -eq 0) {   # nothing on disk yet: use the built-ins in memory
        foreach ($code in $Builtin.Keys) { $result[$code] = Merge-Table $base ($Builtin[$code] | ConvertFrom-Json) $code }
    }
    if (-not $result.Contains($Fallback)) { $result[$Fallback] = $base }
    return $result
}

function Import-Resources {
    $script:Languages = Import-Tables 'lang' $BuiltinLang 'fr'
    $script:Themes    = Import-Tables 'themes' $BuiltinTheme 'dark'
}

# Translated text. Optional values fill {0}, {1}...
function T([string]$Key, [object[]]$Values) {
    $text = $script:Strings[$Key]
    if ($null -eq $text) { return $Key }
    if ($Values) {
        try { return ($text -f $Values) } catch { return $text }   # bad braces in an edited file
    }
    return $text
}

# Apply the current language and theme ($script:Strings and $script:Pal)
function Set-Theme {
    $script:Strings = $script:Languages[$script:Cfg.Lang]
    $theme = $script:Themes[$script:Cfg.Theme]
    $pal = @{}
    foreach ($key in $theme.Keys) {
        $value = $theme[$key]
        if ($value -is [string] -and $value -match '^#[0-9A-Fa-f]{6}$') { $pal[$key] = [System.Drawing.ColorTranslator]::FromHtml($value) }
        else { $pal[$key] = $value }
    }
    $script:Pal = $pal
    $script:UiFont    = New-Object System.Drawing.Font([string]$pal.FontName, [single]$pal.FontSize)
    $script:TitleFont = New-Object System.Drawing.Font([string]$pal.FontName, [single]($pal.FontSize + 4), [System.Drawing.FontStyle]::Bold)
}

# ---------------------------------------------------------------- Configuration
function Get-DefaultLanguage {
    if ($DefaultLang -and $script:Languages.Contains($DefaultLang)) { return $DefaultLang }
    $ui = [System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName
    if ($script:Languages.Contains($ui)) { return $ui }
    return 'fr'
}

function Import-Config {
    $theme = 'dark'
    if ($script:Themes.Contains($DefaultTheme)) { $theme = $DefaultTheme }
    $config = [ordered]@{ Lang = (Get-DefaultLanguage); Theme = $theme }
    foreach ($key in $DefaultOptions.Keys) { $config[$key] = $DefaultOptions[$key] }

    if (Test-Path -LiteralPath $script:ConfigPath) {
        try {
            $json = Read-Json $script:ConfigPath
            foreach ($key in @($config.Keys)) {
                $prop = $json.PSObject.Properties[$key]
                if ($null -eq $prop -or $null -eq $prop.Value) { continue }
                $value = $prop.Value
                if ($key -eq 'Lang')      { if ($script:Languages.Contains([string]$value)) { $config[$key] = [string]$value } }
                elseif ($key -eq 'Theme') { if ($script:Themes.Contains([string]$value)) { $config[$key] = [string]$value } }
                elseif ($config[$key] -is [bool])   { if ($value -is [bool]) { $config[$key] = $value } }
                elseif ($config[$key] -is [int])    { if ($value -is [int] -or $value -is [long]) { $config[$key] = [int]$value } }
                elseif ($config[$key] -is [string]) { if ($value -is [string]) { $config[$key] = $value } }
            }
        } catch { }   # corrupt file: defaults
    }
    $script:Cfg = $config
}
Set-Alias -Name Load-Config -Value Import-Config

# Nothing is written before the first-launch window is completed ($script:CanSave)
function Save-Config {
    if (-not $script:CanSave) { return }
    try {
        [void][System.IO.Directory]::CreateDirectory($script:DataDir)
        Write-TextFile $script:ConfigPath ($script:Cfg | ConvertTo-Json)
    } catch {
        [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn)
    }
}

# ---------------------------------------------------------------- Icons
$script:IconWarnings = New-Object System.Collections.Generic.List[string]

# Returns @{ Icon; Bytes } or $null. Adds a warning when the base64 text is unusable.
function ConvertFrom-IconBase64([string]$Base64, [string]$Label, [System.Drawing.Size]$Size) {
    $clean = ($Base64 -replace '^\s*data:[^,]*,', '') -replace '\s', ''
    if (-not $clean) { return $null }
    $reason = $null
    try { $bytes = [Convert]::FromBase64String($clean) } catch { $reason = T 'icon_not_base64' }
    if (-not $reason) {
        if ($bytes.Length -ge 4 -and $bytes[0] -eq 0x89 -and $bytes[1] -eq 0x50 -and $bytes[2] -eq 0x4E -and $bytes[3] -eq 0x47) {
            $reason = T 'icon_is_png'
        } elseif ($bytes.Length -lt 22 -or $bytes[0] -ne 0 -or $bytes[1] -ne 0 -or $bytes[2] -ne 1 -or $bytes[3] -ne 0) {
            $reason = T 'icon_unreadable'
        } else {
            try {
                $stream = New-Object System.IO.MemoryStream(, $bytes)
                $icon = New-Object System.Drawing.Icon($stream, $Size)
                return @{ Icon = $icon; Bytes = $bytes }
            } catch { $reason = T 'icon_unreadable' }
        }
    }
    $script:IconWarnings.Add((T 'icon_warning' $Label, $reason))
    return $null
}

function Import-Icons {
    $script:IconWarnings.Clear()
    $app = ConvertFrom-IconBase64 $AppIconBase64 (T 'icon_app') ([System.Windows.Forms.SystemInformation]::IconSize)
    $tray = ConvertFrom-IconBase64 $TrayIconBase64 (T 'icon_tray') ([System.Windows.Forms.SystemInformation]::SmallIconSize)
    $script:AppIconBytes = $null
    if ($app) {
        $script:AppIcon = $app.Icon
        $script:AppIconBytes = $app.Bytes
    } elseif ($IsExe) {
        $script:AppIcon = [System.Drawing.Icon]::ExtractAssociatedIcon($SelfPath)   # ps2exe -iconFile
    } else {
        $script:AppIcon = [System.Drawing.SystemIcons]::Application
    }
    if ($tray) { $script:TrayIcon = $tray.Icon } else { $script:TrayIcon = $script:AppIcon }
}

# Write the .ico used by the shortcuts
function Save-IconFile {
    if (-not $script:AppIconBytes) { return }
    try {
        [void][System.IO.Directory]::CreateDirectory($script:DataDir)
        [System.IO.File]::WriteAllBytes($script:IconPath, $script:AppIconBytes)
    } catch { }
}

# ---------------------------------------------------------------- Languages and themes from GitHub
$script:Remote = @{ lang = @(); themes = @(); SyncedVersion = '' }

function Test-ResourceCode([string]$Code) { $Code -match '^[A-Za-z0-9_-]{1,32}$' }

# Cached list of the files available in the repository
function Import-RemoteList {
    $script:Remote = @{ lang = @(); themes = @(); SyncedVersion = '' }
    if (-not (Test-Path -LiteralPath $script:RemotePath)) { return }
    try {
        $json = Read-Json $script:RemotePath
        foreach ($folder in 'lang', 'themes') {
            $script:Remote[$folder] = @($json.$folder | Where-Object { Test-ResourceCode $_ })
        }
        $script:Remote.SyncedVersion = [string]$json.SyncedVersion
    } catch { }
}

function Save-RemoteList {
    if (-not $script:CanSave) { return }
    try {
        [void][System.IO.Directory]::CreateDirectory($script:DataDir)
        Write-TextFile $script:RemotePath ($script:Remote | ConvertTo-Json)
    } catch { }
}

# Download several texts in parallel; a failed download gives $null
function Get-RemoteTexts([string[]]$Urls) {
    $client = New-HttpClient 10
    try {
        $tasks = @(foreach ($url in $Urls) { $client.GetStringAsync($url) })
        try { $null = Wait-Task ([System.Threading.Tasks.Task]::WhenAll([System.Threading.Tasks.Task[]]$tasks)) (T 'dl_running') } catch { }
        $texts = @(foreach ($task in $tasks) {
            if ($task.Status -eq 'RanToCompletion') { $task.Result } else { $null }
        })
        return , $texts
    } finally { $client.Dispose() }
}

# Read the repository folders; returns $false when GitHub cannot be reached
function Update-RemoteList {
    $folders = 'lang', 'themes'
    $urls = foreach ($folder in $folders) { "$ApiUrl/contents/$DataFolderName/$($folder)?ref=$GithubBranch" }
    $texts = Get-RemoteTexts $urls
    $ok = $true
    for ($i = 0; $i -lt $folders.Count; $i++) {
        if (-not $texts[$i]) { $ok = $false; continue }
        try {
            $items = $texts[$i] | ConvertFrom-Json
            $script:Remote[$folders[$i]] = @($items | Where-Object { $_.type -eq 'file' -and $_.name -like '*.json' } |
                ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_.name).ToLowerInvariant() } |
                Where-Object { Test-ResourceCode $_ })
        } catch { $ok = $false }
    }
    return $ok
}

# Download and install (or merge) the given files; returns $true when all succeeded
function Install-Resources([string]$Folder, [string[]]$Codes) {
    if (-not $Codes) { return $true }
    $urls = foreach ($code in $Codes) { "$RawUrl/$DataFolderName/$Folder/$code.json" }
    $texts = Get-RemoteTexts $urls
    $ok = $true
    for ($i = 0; $i -lt $Codes.Count; $i++) {
        try {
            if (-not $texts[$i]) { throw 'no data' }
            $text = $texts[$i].TrimStart([char]0xFEFF)
            if (($text | ConvertFrom-Json) -isnot [System.Management.Automation.PSCustomObject]) { throw 'not an object' }
            Update-ResourceFile $Folder $Codes[$i] $text
        } catch { $ok = $false }
    }
    return $ok
}

# Codes of the files previously downloaded from GitHub
function Get-DownloadedCodes([string]$Folder, $Builtin) {
    $dir = Join-Path (Join-Path $script:DataDir $Folder) '.base'
    if (-not (Test-Path -LiteralPath $dir)) { return }
    Get-ChildItem -LiteralPath $dir -Filter '*.json' -File | ForEach-Object { $_.BaseName } |
        Where-Object { -not $Builtin.Contains($_) -and (Test-Path -LiteralPath (Get-ResourcePath $Folder $_)) }
}

# Refresh the remote list and update the downloaded files
function Sync-Resources([switch]$ShowErrors) {
    $ok = Update-RemoteList
    foreach ($set in @(@{ Folder = 'lang'; Builtin = $BuiltinLang }, @{ Folder = 'themes'; Builtin = $BuiltinTheme })) {
        $codes = @(Get-DownloadedCodes $set.Folder $set.Builtin | Where-Object { $script:Remote[$set.Folder] -contains $_ })
        if (-not (Install-Resources $set.Folder $codes)) { $ok = $false }
    }
    if ($ok) { $script:Remote.SyncedVersion = $Version }
    Save-RemoteList
    if (-not $ok -and $ShowErrors) { [void](Show-Msg (T 'dl_failed' ([Uri]$RepoUrl).Host) -Warn) }
}

# Installed entries plus the downloadable ones (marked with an arrow)
function Get-Choices([string]$Folder, $Installed) {
    $choices = [ordered]@{}
    foreach ($code in $Installed.Keys) { $choices[$code] = $Installed[$code] }
    foreach ($code in $script:Remote[$Folder]) {
        if ($choices.Contains($code)) { continue }
        $name = $code
        if ($Folder -eq 'lang') {
            try { $name = [System.Globalization.CultureInfo]::GetCultureInfo($code).NativeName } catch { }
        }
        $name = $name.Substring(0, 1).ToUpper() + $name.Substring(1)
        $choices[$code] = @{ _name = "$name  $([char]0x2193)" }
    }
    return $choices
}

# ---------------------------------------------------------------- UI factories
function New-BaseForm([string]$Title, [int]$Width, [int]$Height) {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = $Title
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $form.ClientSize = New-Object System.Drawing.Size((S $Width), (S $Height))
    $form.FormBorderStyle = 'FixedSingle'
    $form.MaximizeBox = $false
    $form.StartPosition = 'CenterScreen'
    $form.BackColor = $script:Pal.Back
    $form.ForeColor = $script:Pal.Text
    $form.Font = $script:UiFont
    $form.Icon = $script:AppIcon
    $form.Add_HandleCreated({
        if ($script:Pal.DarkTitleBar) {
            $on = 1
            if ([TemplateNative]::DwmSetWindowAttribute($this.Handle, 20, [ref]$on, 4) -ne 0) {
                [void][TemplateNative]::DwmSetWindowAttribute($this.Handle, 19, [ref]$on, 4)
            }
        }
    })
    $form.Add_Shown({
        if ($script:NeedRestore) {   # first window after a hidden relaunch
            $script:NeedRestore = $false
            [void][TemplateNative]::ShowWindow($this.Handle, 9)   # SW_RESTORE
            [void][TemplateNative]::SetForegroundWindow($this.Handle)
        }
    })
    return $form
}

# Common placement for every control (values are 96-DPI units)
function Add-Control($Parent, $Control, [int]$X, [int]$Y, [int]$Width, [int]$Height) {
    $Control.Location = New-Object System.Drawing.Point((S $X), (S $Y))
    $Control.Size = New-Object System.Drawing.Size((S $Width), (S $Height))
    $Parent.Controls.Add($Control)
    return $Control
}

function New-Zone($Parent, [int]$X, [int]$Y, [int]$Width, [int]$Height) {
    $zone = New-Object System.Windows.Forms.Panel
    $zone.BackColor = $script:Pal.Panel
    Add-Control $Parent $zone $X $Y $Width $Height
}

function New-Label($Parent, [string]$Text, [int]$X, [int]$Y, [int]$Width, [int]$Height = 22, [switch]$Muted, [switch]$Title) {
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.UseMnemonic = $false
    $label.AutoEllipsis = $true
    if ($Muted) { $label.ForeColor = $script:Pal.Muted }
    if ($Title) { $label.Font = $script:TitleFont; $label.ForeColor = $script:Pal.Text }
    Add-Control $Parent $label $X $Y $Width $Height
}

function New-Btn($Parent, [string]$Text, [int]$X, [int]$Y, [int]$Width, [int]$Height, [scriptblock]$OnClick, [switch]$Primary) {
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $Text
    $button.UseMnemonic = $false
    $button.FlatStyle = 'Flat'
    $button.FlatAppearance.BorderColor = $script:Pal.Border
    if ($Primary) {
        $button.BackColor = $script:Pal.Accent
        $button.ForeColor = $script:Pal.AccentText
    } else {
        $button.BackColor = $script:Pal.Control
        $button.ForeColor = $script:Pal.Text
        $button.FlatAppearance.MouseOverBackColor = $script:Pal.ControlHover
    }
    if ($OnClick) { $button.Add_Click($OnClick) }
    Add-Control $Parent $button $X $Y $Width $Height
}

function New-Check($Parent, [string]$Text, [int]$X, [int]$Y, [int]$Width, [bool]$Checked) {
    $check = New-Object System.Windows.Forms.CheckBox
    $check.Text = $Text
    $check.UseMnemonic = $false
    $check.Checked = $Checked
    $check.ForeColor = $script:Pal.Text
    Add-Control $Parent $check $X $Y $Width 24
}

function New-CloseBtn($Form, $Parent, [int]$X, [int]$Y, [int]$Width = 96) {
    $button = New-Btn $Parent (T 'close') $X $Y $Width 30 { $this.FindForm().Close() }
    $Form.CancelButton = $button
    return $button
}

function New-TextBox($Parent, [string]$Text, [int]$X, [int]$Y, [int]$Width, [switch]$ReadOnly) {
    $box = New-Object System.Windows.Forms.TextBox
    $box.Text = $Text
    $box.ReadOnly = [bool]$ReadOnly
    $box.BorderStyle = 'FixedSingle'
    $box.BackColor = $script:Pal.Control
    $box.ForeColor = $script:Pal.Text
    Add-Control $Parent $box $X $Y $Width 24
}

# Combo filled from a table of tables (uses the _name of each entry); Tag holds the codes
function New-Combo($Parent, $Table, [string]$Selected, [int]$X, [int]$Y, [int]$Width) {
    $combo = New-Object System.Windows.Forms.ComboBox
    $combo.DropDownStyle = 'DropDownList'
    $combo.FlatStyle = 'Flat'
    $combo.BackColor = $script:Pal.Control
    $combo.ForeColor = $script:Pal.Text
    $codes = @($Table.Keys)
    foreach ($code in $codes) { [void]$combo.Items.Add([string]$Table[$code]['_name']) }
    $combo.Tag = $codes
    $combo.SelectedIndex = [array]::IndexOf($codes, $Selected)
    Add-Control $Parent $combo $X $Y $Width 24
}

function Show-Dialog($Form) {
    $script:FenetreVue = $true
    if ($script:MainForm -and $script:MainForm.Visible) { $Form.StartPosition = 'CenterParent' }
    [void]$Form.ShowDialog()
}

# Themed message box. With -YesNo, returns $true when the user picks Yes.
function Show-Msg([string]$Text, [switch]$YesNo, [switch]$Warn) {
    $form = New-BaseForm $AppName 400 160
    $form.MinimizeBox = $false
    $label = New-Object System.Windows.Forms.Label
    $label.UseMnemonic = $false
    $label.Text = $Text
    $label.AutoSize = $true
    $label.MaximumSize = New-Object System.Drawing.Size((S 368), 0)
    $label.Location = New-Object System.Drawing.Point((S 16), (S 18))
    if ($Warn) { $label.ForeColor = $script:Pal.Warning }
    $form.Controls.Add($label)
    $top = [int][math]::Ceiling($label.PreferredHeight / $DpiScale) + 36
    $form.ClientSize = New-Object System.Drawing.Size((S 400), (S ($top + 46)))
    if ($YesNo) {
        $yes = New-Btn $form (T 'yes') 184 $top 96 30 -Primary
        $yes.DialogResult = 'Yes'
        $no = New-Btn $form (T 'no') 288 $top 96 30
        $no.DialogResult = 'No'
        $form.AcceptButton = $yes
        $form.CancelButton = $no
    } else {
        $ok = New-Btn $form (T 'ok') 288 $top 96 30 -Primary
        $ok.DialogResult = 'OK'
        $form.AcceptButton = $ok
        $form.CancelButton = $ok
    }
    Show-Dialog $form
    $answer = $form.DialogResult -eq 'Yes'
    $form.Dispose()
    return $answer
}

# Close every window, main window last
function Stop-App {
    $script:Reopen = $false
    $forms = @([System.Windows.Forms.Application]::OpenForms)
    [array]::Reverse($forms)
    foreach ($form in $forms) { $form.Close() }
}

function Open-ProgramFolder {
    Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"{0}"' -f $SelfPath)
}

# ---------------------------------------------------------------- Windows integration
function Set-Shortcut([string]$LinkPath, [string]$Program) {
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut($LinkPath)
    if ([System.IO.Path]::GetExtension($Program) -eq '.ps1') {
        $link.TargetPath = $PowerShellExe
        $link.Arguments = Get-ScriptArguments $Program
        $link.WindowStyle = 7   # minimized: no console flash
    } else {
        $link.TargetPath = $Program
        $link.Arguments = ''
    }
    $link.WorkingDirectory = Split-Path -Parent $Program
    if (Test-Path -LiteralPath $script:IconPath) { $link.IconLocation = "$($script:IconPath),0" }
    $link.Save()
    [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
}

# Write the enabled autostart value and shortcuts; -RemoveDisabled also deletes the others
function Update-Integration([string]$Program, [switch]$RemoveDisabled) {
    try {
        Save-IconFile
        $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
        if ($script:Cfg.AutoStart) {
            if ([System.IO.Path]::GetExtension($Program) -eq '.ps1') {
                $command = '"{0}" {1}' -f $PowerShellExe, (Get-ScriptArguments $Program)
            } else {
                $command = '"{0}"' -f $Program
            }
            if (-not (Test-Path $runKey)) { $null = New-Item -Path $runKey -Force }
            $null = New-ItemProperty -Path $runKey -Name $RunValueName -Value $command -PropertyType String -Force -ErrorAction Stop
        } elseif ($RemoveDisabled) {
            Remove-ItemProperty -Path $runKey -Name $RunValueName -ErrorAction SilentlyContinue
        }

        $links = @(
            @{ On = $script:Cfg.StartMenuShortcut; Path = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) "$StartMenuName.lnk" }
            @{ On = $script:Cfg.DesktopShortcut; Path = Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) "$DesktopName.lnk" }
        )
        foreach ($link in $links) {
            if ($link.On) { Set-Shortcut $link.Path $Program }
            elseif ($RemoveDisabled -and (Test-Path -LiteralPath $link.Path)) { Remove-Item -LiteralPath $link.Path -Force -ErrorAction Stop }
        }
    } catch {
        [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn)
    }
}

# ---------------------------------------------------------------- First launch and install
function Test-RiskyFolder([string]$Folder) {
    try { $full = [System.IO.Path]::GetFullPath($Folder).TrimEnd('\') } catch { return $true }
    $under = { param($root) $root -and ($full -eq $root.TrimEnd('\') -or $full.StartsWith($root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) }

    foreach ($safe in @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramW6432, $env:ProgramData)) {
        if (& $under $safe) { return $false }
    }
    if ($full -eq [System.IO.Path]::GetPathRoot($full + '\').TrimEnd('\')) { return $true }
    if ((& $under $env:SystemRoot) -or (& $under ([System.IO.Path]::GetTempPath()))) { return $true }

    $exact = @('UserProfile', 'DesktopDirectory', 'MyDocuments', 'MyPictures', 'MyVideos', 'MyMusic') |
        ForEach-Object { [Environment]::GetFolderPath($_) }
    $exact += Join-Path $env:USERPROFILE 'Downloads'
    foreach ($path in $exact) {
        if ($path -and $full -eq $path.TrimEnd('\')) { return $true }
    }
    if (Test-Path -LiteralPath $full) {
        $others = @(Get-ChildItem -LiteralPath $full -File -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -ne $SelfPath })
        if ($others.Count -ge 5) { return $true }
    }
    return $false
}

# Copy the program, prepare its data, apply the options and start it. Returns $true on success.
function Install-App([string]$Folder, [bool]$DeleteOld, [string]$Lang) {
    try {
        $Folder = [System.IO.Path]::GetFullPath($Folder)
        [void][System.IO.Directory]::CreateDirectory($Folder)
        $target = Join-Path $Folder ($AppName + [System.IO.Path]::GetExtension($SelfPath))
        if ($target -ne $SelfPath) {
            if ((Test-Path -LiteralPath $target) -and -not (Show-Msg (T 'exists_confirm') -YesNo)) { return $false }
            Copy-Item -LiteralPath $SelfPath -Destination $target -Force -ErrorAction Stop
            if ((Get-Sha256 $target) -ne (Get-Sha256 $SelfPath)) { throw (T 'upd_bad_hash') }
        }
        Set-DataDir $Folder
        Initialize-DataFiles
        $script:CanSave = $true
        Use-Language $Lang
        Save-Config
        $script:Remote.SyncedVersion = $Version
        Save-RemoteList
        Update-Integration -Program $target -RemoveDisabled
        if ($DeleteOld -and $target -ne $SelfPath) {
            $info = @{ Path = $SelfPath; Hash = (Get-Sha256 $SelfPath) }
            Write-TextFile $script:CleanupPath ($info | ConvertTo-Json)
        }
        Start-App -Path $target
        return $true
    } catch {
        $script:CanSave = $false
        Set-DataDir (Split-Path -Parent $SelfPath)
        [void](Show-Msg (T 'install_failed' $_.Exception.Message) -Warn)
        return $false
    }
}

# Switch to a language, downloading it first if needed (stays in French on failure)
function Use-Language([string]$Code) {
    Import-Resources
    if (-not $script:Languages.Contains($Code)) {
        if (Install-Resources 'lang' @($Code)) { Import-Resources }
    }
    if ($script:Languages.Contains($Code)) { $script:Cfg.Lang = $Code }
    else { [void](Show-Msg (T 'dl_failed' $Code) -Warn) }
}

# Returns @{ Result = 'stay' | 'installed' | 'cancel'; Lang }. The installer is always in French.
function Show-FirstLaunch {
    $current = Split-Path -Parent $SelfPath
    $default = $current
    if (Test-RiskyFolder $current) { $default = Join-Path $env:USERPROFILE $AppName }
    $script:Cfg.Lang = 'fr'
    Set-Theme
    $null = Update-RemoteList   # offline: only French is offered

    $choices = Get-Choices 'lang' $script:Languages
    $lang = [System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName
    if (-not $choices.Contains($lang)) { $lang = 'fr' }
    $state = @{ Result = 'cancel'; Lang = $lang; Boxes = @{} }

    $form = New-BaseForm "$AppName - $(T 'first_title')" 480 420
    [void](New-Label $form (T 'first_intro') 16 12 448 40)
    [void](New-Label $form (T 'first_folder') 16 56 448)
    $state.Text = New-TextBox $form $default 16 80 336
    [void](New-Btn $form (T 'browse') 360 78 104 28 {
        $folder = Select-Dossier $this.FindForm() (T 'first_folder') $state.Text.Text.Trim()
        if ($folder) { $state.Text.Text = $folder }
    })
    $state.Warning = New-Label $form (T 'risky_warning') 16 108 448 36
    $state.Warning.ForeColor = $script:Pal.Warning
    $state.Warning.Visible = Test-RiskyFolder $default
    $state.Text.Add_TextChanged({ $state.Warning.Visible = Test-RiskyFolder $this.Text })

    [void](New-Label $form (T 'lbl_language') 16 150 140)
    $state.Combo = New-Combo $form $choices $lang 160 147 200

    $options = @(
        @{ Key = 'StartMenuShortcut'; Text = T 'opt_startmenu' }
        @{ Key = 'MinToTray'; Text = T 'opt_tray' }
    )
    $y = 184
    foreach ($option in $options) {
        $state.Boxes[$option.Key] = New-Check $form $option.Text 16 $y 448 $script:Cfg[$option.Key]
        $y += 28
    }
    $state.Delete = New-Check $form (T 'opt_delete_old') 16 $y 448 $false

    # Copy the window values into the state and the config
    $state.Read = {
        $state.Folder = $state.Text.Text.Trim()
        $state.DeleteOld = $state.Delete.Checked
        $state.Lang = $state.Combo.Tag[$state.Combo.SelectedIndex]
        foreach ($key in $state.Boxes.Keys) { $script:Cfg[$key] = $state.Boxes[$key].Checked }
    }

    [void](New-Btn $form (T 'btn_install') 16 364 220 40 {
        & $state.Read
        if (-not $state.Folder) { return }
        if ((Test-RiskyFolder $state.Folder) -and -not (Show-Msg (T 'risky_confirm') -YesNo -Warn)) { return }
        if (Install-App $state.Folder $state.DeleteOld $state.Lang) {
            $state.Result = 'installed'
            $this.FindForm().Close()
        }
    } -Primary)
    [void](New-Btn $form (T 'btn_stay') 244 364 220 40 {
        & $state.Read
        $state.Result = 'stay'
        $this.FindForm().Close()
    })
    Show-Dialog $form
    $form.Dispose()
    return @{ Result = $state.Result; Lang = $state.Lang }
}

# Delete the old file left by the installer (a few retries, only if unchanged)
function Start-Cleanup {
    if (-not (Test-Path -LiteralPath $script:CleanupPath)) { return }
    try { $info = Read-Json $script:CleanupPath } catch { $info = $null }
    $valid = $info -and $info.Path -and $info.Hash -and
        (@('.ps1', '.exe') -contains [System.IO.Path]::GetExtension([string]$info.Path)) -and
        ([string]$info.Path -ne $SelfPath)
    if (-not $valid) { Remove-Item -LiteralPath $script:CleanupPath -Force -ErrorAction SilentlyContinue; return }

    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 2000
    $timer.Tag = @{ Path = [string]$info.Path; Hash = [string]$info.Hash; Tries = 0 }
    $timer.Add_Tick({
        $job = $this.Tag
        $job.Tries++
        $done = $false
        try {
            if (-not (Test-Path -LiteralPath $job.Path)) { $done = $true }
            elseif ((Get-Sha256 $job.Path) -ne $job.Hash) { $done = $true }   # changed: keep it
            else { Remove-Item -LiteralPath $job.Path -Force -ErrorAction Stop; $done = $true }
        } catch { }
        if ($done -or $job.Tries -ge 8) {
            $this.Stop(); $this.Dispose()
            Remove-Item -LiteralPath $script:CleanupPath -Force -ErrorAction SilentlyContinue
        }
    })
    $timer.Start()
}

# ---------------------------------------------------------------- Updates
$script:Check = $null   # pending check: @{ Task; Client; Silent; Timer }

function New-HttpClient([int]$TimeoutSeconds) {
    Import-LazyAssembly 'System.Net.Http'
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
    $client = New-Object System.Net.Http.HttpClient
    $client.Timeout = [TimeSpan]::FromSeconds($TimeoutSeconds)
    $client.DefaultRequestHeaders.Add('User-Agent', $AppName)
    return $client
}

function ConvertTo-Version([string]$Text) {
    if ($Text -notmatch '^\s*[vV]?(\d+)\.(\d+)\.(\d+)\s*$') { return $null }
    New-Object System.Version([int]$Matches[1], [int]$Matches[2], [int]$Matches[3])
}

# Asynchronous check of the latest GitHub release
function Start-UpdateCheck([switch]$Silent) {
    if ($script:Check) {
        if (-not $Silent) { $script:Check.Silent = $false }
        return
    }
    try {
        $client = New-HttpClient 10
        $task = $client.GetStringAsync("$ApiUrl/releases/latest")
    } catch {
        if (-not $Silent) { [void](Show-Msg (T 'upd_error' $_.Exception.Message) -Warn) }
        return
    }
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 250
    $script:Check = @{ Task = $task; Client = $client; Silent = [bool]$Silent; Timer = $timer }
    $timer.Add_Tick({ if ($script:Check -and $script:Check.Task.IsCompleted) { Complete-UpdateCheck } })
    $timer.Start()
}

function Complete-UpdateCheck {
    $check = $script:Check
    $script:Check = $null
    $check.Timer.Stop(); $check.Timer.Dispose()
    try {
        $release = $check.Task.GetAwaiter().GetResult() | ConvertFrom-Json
        $latest = ConvertTo-Version $release.tag_name
        if (-not $latest) { throw "Invalid tag: $($release.tag_name)" }
        if ($latest -gt (ConvertTo-Version $Version)) {
            if ($script:MainForm -and -not $script:MainForm.Visible) { Restore-MainWindow }
            if (Show-Msg (T 'upd_ask' "$latest") -YesNo) { Install-Update $release }
        } elseif (-not $check.Silent) {
            [void](Show-Msg (T 'upd_latest'))
        }
    } catch {
        if (-not $check.Silent) { [void](Show-Msg (T 'upd_error' $_.Exception.Message) -Warn) }
    } finally {
        $check.Client.Dispose()
    }
}

# Small waiting window until an async task ends, then returns its result
function Wait-Task($Task, [string]$Text) {
    $script:WaitTask = $Task
    $form = New-BaseForm $AppName 360 80
    $form.ControlBox = $false
    [void](New-Label $form $Text 16 28 328)
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 200
    $timer.Tag = $form
    $timer.Add_Tick({ if ($script:WaitTask.IsCompleted) { $this.Stop(); $this.Tag.Close() } })
    $form.Add_FormClosing({ if (-not $script:WaitTask.IsCompleted) { $_.Cancel = $true } })
    $timer.Start()
    Show-Dialog $form
    $timer.Dispose()
    $form.Dispose()
    return , ($Task.GetAwaiter().GetResult())   # keep byte[] as one object
}

# Release asset with this exact name; only links to the releases of this repository are accepted
function Get-AssetUrl($Release, [string]$Name) {
    $asset = @($Release.assets) | Where-Object { $_.name -ceq $Name } | Select-Object -First 1
    if (-not $asset) { return $null }
    $url = [string]$asset.browser_download_url
    if (-not $url.StartsWith("$RepoUrl/releases/download/", [StringComparison]::OrdinalIgnoreCase)) { throw (T 'upd_bad_link') }
    return $url
}

# Throws when the downloaded program is not usable
function Test-Download([string]$Path) {
    if ([System.IO.Path]::GetExtension($SelfPath) -eq '.ps1') {
        $tokens = $null; $errors = $null
        $code = [System.IO.File]::ReadAllText($Path, $Utf8)
        $null = [System.Management.Automation.Language.Parser]::ParseInput($code, [ref]$tokens, [ref]$errors)
        if (-not $code.Trim() -or $errors.Count -gt 0) { throw (T 'upd_bad_file') }
    } else {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        if ($bytes.Length -lt 2 -or $bytes[0] -ne 0x4D -or $bytes[1] -ne 0x5A) { throw (T 'upd_bad_file') }
    }
}

# Exe: a hidden helper waits for this process to exit, swaps the files and restarts
function Start-SwapHelper([string]$NewFile, [string]$BackupFile) {
    $q = { param($s) "'" + [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($s) + "'" }
    $helper = @"
Wait-Process -Id $PID -Timeout 60 -ErrorAction SilentlyContinue
`$swapped = `$false
for (`$i = 0; `$i -lt 30 -and -not `$swapped; `$i++) {
    try { [System.IO.File]::Replace($(& $q $NewFile), $(& $q $SelfPath), $(& $q $BackupFile)); `$swapped = `$true }
    catch { Start-Sleep -Milliseconds 500 }
}
if (`$swapped) { Start-Process -FilePath $(& $q $SelfPath) -ArgumentList '-Updated' }
else { Start-Process -FilePath $(& $q $SelfPath) }
"@
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($helper))
    Start-Process -FilePath $PowerShellExe -ArgumentList "-NoProfile -WindowStyle Hidden -EncodedCommand $encoded" -WindowStyle Hidden
}

function Install-Update($Release) {
    $client = $null
    $newFile = "$SelfPath.new"
    try {
        $assetName = $AppName + [System.IO.Path]::GetExtension($SelfPath)
        $url = Get-AssetUrl $Release $assetName
        if (-not $url) { throw (T 'upd_no_asset' $assetName) }
        $client = New-HttpClient 120
        $bytes = Wait-Task $client.GetByteArrayAsync($url) (T 'upd_downloading')
        [System.IO.File]::WriteAllBytes($newFile, $bytes)

        $hashUrl = Get-AssetUrl $Release "$assetName.sha256"
        if ($hashUrl) {
            $hashText = Wait-Task $client.GetStringAsync($hashUrl) (T 'upd_downloading')
            if ($hashText -notmatch '\b[0-9A-Fa-f]{64}\b' -or $Matches[0] -ne (Get-Sha256 $newFile)) { throw (T 'upd_bad_hash') }
        }
        Test-Download $newFile

        $backup = "$SelfPath.bak"
        if ($IsExe) {
            Start-SwapHelper $newFile $backup
        } else {
            [System.IO.File]::Replace($newFile, $SelfPath, $backup)
            Start-App -Path $SelfPath -AfterUpdate
        }
        Stop-App
    } catch {
        Remove-Item -LiteralPath $newFile -Force -ErrorAction SilentlyContinue
        [void](Show-Msg (T 'upd_failed' $_.Exception.Message) -Warn)
    } finally {
        if ($client) { $client.Dispose() }
    }
}

function Show-Updates {
    $form = New-BaseForm "$AppName - $(T 'updates')" 440 320
    [void](New-Label $form "$AppName v$Version" 16 12 408 30 -Title)
    [void](New-Label $form (T 'upd_author' $Author) 16 48 408)
    $link = New-Object System.Windows.Forms.LinkLabel
    $link.Text = $RepoUrl
    $link.LinkColor = $script:Pal.Text
    $link.ActiveLinkColor = $script:Pal.Accent
    $link.Add_LinkClicked({ Start-Process $RepoUrl })
    [void](Add-Control $form $link 16 72 408 22)
    if ($IsExe) { $kind = T 'upd_kind_exe' } else { $kind = T 'upd_kind_script' }
    [void](New-Label $form $kind 16 98 408 -Muted)
    [void](New-TextBox $form $SelfPath 16 124 272 -ReadOnly)
    [void](New-Btn $form (T 'open_folder') 296 122 128 28 { Open-ProgramFolder })
    $startup = New-Check $form (T 'upd_startup') 16 162 408 $script:Cfg.CheckUpdates
    $startup.Add_CheckedChanged({ $script:Cfg.CheckUpdates = $this.Checked; Save-Config })
    [void](New-Btn $form (T 'upd_check') 16 202 200 36 { Start-UpdateCheck } -Primary)
    [void](New-Btn $form (T 'upd_manual') 224 202 200 36 { Start-Process "$RepoUrl/releases" })
    [void](New-CloseBtn $form $form 328 274)
    Show-Dialog $form
    $form.Dispose()
}

# ---------------------------------------------------------------- Settings
function Show-Settings {
    $form = New-BaseForm "$AppName - $(T 'settings_title')" 440 354
    $ui = @{ Reopen = $false }

    # Zone 1: language and theme
    $zone = New-Zone $form 12 12 416 82
    [void](New-Label $zone (T 'lbl_language') 12 15 140)
    $langCombo = New-Combo $zone (Get-Choices 'lang' $script:Languages) $script:Cfg.Lang 160 12 204
    [void](New-Label $zone (T 'lbl_theme') 12 49 140)
    $themeCombo = New-Combo $zone (Get-Choices 'themes' $script:Themes) $script:Cfg.Theme 160 46 204
    $langCombo.Add_SelectedIndexChanged({
        Use-Language $this.Tag[$this.SelectedIndex]
        Save-Config; $ui.Reopen = $true; $this.FindForm().Close()
    })
    $themeCombo.Add_SelectedIndexChanged({
        $code = $this.Tag[$this.SelectedIndex]
        if (-not $script:Themes.Contains($code)) {
            if (Install-Resources 'themes' @($code)) { Import-Resources }
        }
        if ($script:Themes.Contains($code)) { $script:Cfg.Theme = $code }
        else { [void](Show-Msg (T 'dl_failed' $code) -Warn) }
        Save-Config; $ui.Reopen = $true; $this.FindForm().Close()
    })
    $refresh = New-Btn $zone ([string][char]0xE72C) 374 26 30 30 {
        Sync-Resources -ShowErrors
        Import-Resources   # also picks up files added by hand
        if (-not $script:Languages.Contains($script:Cfg.Lang)) { $script:Cfg.Lang = 'fr' }
        if (-not $script:Themes.Contains($script:Cfg.Theme)) { $script:Cfg.Theme = 'dark' }
        $ui.Reopen = $true; $this.FindForm().Close()
    }
    $refresh.Font = New-Object System.Drawing.Font('Segoe MDL2 Assets', 10)
    $tip = New-Object System.Windows.Forms.ToolTip
    $tip.SetToolTip($refresh, (T 'refresh'))

    # Zone 2: big buttons (add your own sub-windows here)
    $zone = New-Zone $form 12 104 416 114
    [void](New-Btn $zone (T 'options_titre') 12 12 192 44 { Show-OptionsPreparation })
    [void](New-Btn $zone (T 'open_folder') 212 12 192 44 { Open-ProgramFolder })
    $reset = New-Btn $zone (T 'reset_bouton') 12 66 392 36 { Invoke-ResetComplet }
    $reset.ForeColor = $script:Pal.Warning
    $reset.FlatAppearance.BorderColor = $script:Pal.Warning

    # Zone 3: options
    $zone = New-Zone $form 12 228 416 68
    $rows = @(
        @{ Key = 'StartMenuShortcut'; Text = T 'opt_startmenu' }
        @{ Key = 'MinToTray'; Text = T 'opt_tray' }
    )
    $y = 8
    foreach ($row in $rows) {
        $box = New-Check $zone $row.Text 12 $y 392 $script:Cfg[$row.Key]
        $box.Tag = $row.Key
        $ui[$row.Key] = $box
        $y += 26
        $box.Add_CheckedChanged({
            $key = [string]$this.Tag
            $script:Cfg[$key] = $this.Checked
            Save-Config
            if (@('AutoStart', 'StartMenuShortcut', 'DesktopShortcut') -contains $key) {
                Update-Integration -Program $SelfPath -RemoveDisabled
            }
            if ($key -eq 'MinToTray') {
                if ($script:Tray) { $script:Tray.Visible = $this.Checked }
            }
        })
    }

    # Zone 4: footer
    [void](New-Label $form "$AppName v$Version" 12 317 204 -Muted)
    [void](New-Btn $form (T 'updates') 220 312 108 30 { Show-Updates })
    [void](New-CloseBtn $form $form 332 312)

    Show-Dialog $form
    $tip.Dispose()
    $form.Dispose()
    TrimMemory
    if ($ui.Reopen -and $script:MainForm) {   # apply language / theme: reopen the windows
        $script:Reopen = $true
        $script:ReopenSettings = $true
        $script:MainForm.Close()
    }
}

# ---------------------------------------------------------------- Main window plumbing
function Restore-MainWindow {
    $script:MainForm.Show()
    $script:MainForm.WindowState = 'Normal'
    $script:MainForm.Activate()
    [void][TemplateNative]::SetForegroundWindow($script:MainForm.Handle)
    Set-TimerPace $false
}

function New-TrayIcon {
    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    $show = $menu.Items.Add((T 'tray_show'))
    $show.Add_Click({ Restore-MainWindow })
    $quit = $menu.Items.Add((T 'tray_quit'))
    $quit.Add_Click({ Stop-App })
    $tray = New-Object System.Windows.Forms.NotifyIcon
    $tray.Icon = $script:TrayIcon
    $tray.Text = $AppName.Substring(0, [math]::Min(63, $AppName.Length))
    $tray.ContextMenuStrip = $menu
    $tray.Add_DoubleClick({ Restore-MainWindow })
    $tray.Visible = $script:Cfg.MinToTray
    return $tray
}

# Call this when your main action has started: close, else tray, else minimize
function Invoke-AfterStart {
    if ($script:Cfg.CloseAfterStart) { Stop-App }
    elseif ($script:Cfg.MinToTray -or $script:Cfg.MinimizeWindow) { $script:MainForm.WindowState = 'Minimized' }
}

# Actions done once, when the first main window is shown
function Invoke-Startup {
    foreach ($warning in $script:IconWarnings) { [void](Show-Msg $warning -Warn) }
    if ($Updated) { [void](Show-Msg (T 'upd_done' $Version)) }
    Start-Cleanup
    Start-Delayed 4000 { TrimMemory }
    if ($script:Cfg.CheckUpdates -and -not $Updated) { Start-UpdateCheck -Silent }
}

# Show the main window until it closes; reopens after a language or theme change
function Start-MainLoop {
    $script:StartupDone = $false
    do {
        $script:Reopen = $false
        Set-Theme
        $script:MainForm = New-MainWindow
        $script:Tray = New-TrayIcon
        $script:MainForm.Add_Resize({
            if ($this.WindowState -eq 'Minimized') {
                if ($script:Cfg.MinToTray) { $this.Hide() }
                Set-TimerPace $true
                TrimMemory
            } else {
                Set-TimerPace $false
            }
        })
        $script:MainForm.Add_Shown({
            if (-not $script:StartupDone) {
                $script:StartupDone = $true
                Invoke-Startup
            } elseif ($script:ReopenSettings) {
                $script:ReopenSettings = $false
                Show-Settings
            }
        })
        [System.Windows.Forms.Application]::Run($script:MainForm)
        $script:Tray.Visible = $false
        $script:Tray.Dispose()
        $script:MainForm.Dispose()
        $script:MainForm = $null
    } while ($script:Reopen)
    if ($script:Check) { $script:Check.Timer.Stop(); $script:Check.Client.Dispose(); $script:Check = $null }
    foreach ($timer in $script:AppTimers) { $timer.Stop(); $timer.Dispose() }
    $script:AppTimers.Clear()
}

# ---------------------------------------------------------------- Startup
function Start-Framework {
    $script:NeedRestore = [bool]$Relaunched -and -not $IsExe
    $script:MainForm = $null
    $script:Tray = $null
    $script:ReopenSettings = $false

    Set-DataDir (Split-Path -Parent $SelfPath)
    $firstLaunch = -not $IsIse -and -not $Updated -and -not (Test-Path -LiteralPath $script:ConfigPath)
    $script:CanSave = -not $firstLaunch

    if (-not $firstLaunch) { try { Initialize-DataFiles } catch { } }   # read-only folder: built-ins
    Import-Resources
    Import-RemoteList
    Import-Config
    Set-Theme
    Import-Icons

    if ($firstLaunch) {
        $choice = Show-FirstLaunch
        if ($choice.Result -ne 'stay') { return }
        $script:CanSave = $true
        try { Initialize-DataFiles } catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn) }
        Use-Language $choice.Lang
        Set-Theme
        Import-Icons
        Save-Config
        $script:Remote.SyncedVersion = $Version
        Save-RemoteList
        Update-Integration -Program $SelfPath -RemoveDisabled
    } else {
        if (-not (Test-Path -LiteralPath $script:ConfigPath)) { Save-Config }
        Save-IconFile
        if (-not $IsIse) { Update-Integration -Program $SelfPath }   # follow a moved file
        # New program version: update the downloaded files (retried next start on failure)
        if ($script:Remote.SyncedVersion -ne $Version) {
            if (@(Get-DownloadedCodes 'lang' $BuiltinLang) + @(Get-DownloadedCodes 'themes' $BuiltinTheme)) {
                Sync-Resources
                Import-Resources
                Set-Theme
            } else {
                $script:Remote.SyncedVersion = $Version
                Save-RemoteList
            }
        }
    }
    Start-MainLoop
}


# ######################################################################
#                          YOUR APP STARTS HERE
#  InstallationPC : moteur de phases et d'etapes.
#
#  Les etapes sont dans InstallationPCData\scripts\phase1 a phase4, lances dans
#  l'ordre de leur nom. L'avancement est ecrit sur le disque avant et apres
#  chaque etape : il survit aux redemarrages et aux changements de session.
#  Code et commentaires en francais, volontairement sans accents.
# ######################################################################

# ---------------------------------------------------------------- Constantes
# Session attendue pour chaque phase :
#   locale  = compte local administrateur (session temporaire)
#   admin   = compte Administrateur integre (SID local finissant par -500)
#   domaine = compte du domaine, administrateur du PC
# La phase 4 prepare le profil Default. Ce qui depend de l'utilisateur fait l'objet d'un autre script.
$Phases = @(
    @{ Id = 1; Session = 'locale'; Identifiants = @('AdminLocal') }
    @{ Id = 2; Session = 'admin'; Identifiants = @('Domaine') }
    @{ Id = 3; Session = 'domaine'; Identifiants = @() }
    @{ Id = 4; Session = 'domaine'; Identifiants = @() }
)

# Codes retour compris par le moteur (tout autre code = erreur)
$CodeAvertissement = 101
$CodeIgnoree       = 102
$CodeReprise       = 103            # redemarrer puis relancer la meme etape
$CodeRefus         = 104            # identifiant refuse, voir la ligne [REFUS]
$CodeSansReponse   = 105            # fenetre de question fermee sans reponse
$CodesRedemarrage  = @(3010, 1641)  # etape reussie, redemarrage necessaire (codes MSI)

$StatutsFinis = @('ok', 'avertissement', 'ignoree', 'forcee')   # forcee = marquee faite sans execution
$IdControle    = 'controle-final'   # scripts\controle-final.ps1, lance apres la derniere etape de la phase 4
$CleReset     = 'ResetComplet'     # sous $CleRegistre, cle volatile : PC remis a zero, en attente d'une nouvelle installation
$CleResets    = 'Resets'           # sous $CleRegistre : une valeur par compte a remettre a zero, voir Clear-AncienPoste
$ClePending   = 'SOFTWARE\InstallationPC\RedemarrageRequis'   # cle volatile : Windows l'efface au redemarrage
$Utf8Bom      = New-Object System.Text.UTF8Encoding($true)

$NomsIdentifiants = @('AdminLocal', 'Domaine')
$VerrouMoteur     = 'Global\InstallationPC'   # un seul moteur a la fois sur le poste
$VerrouSession    = 'Local\InstallationPC'    # une seule fenetre par session
$VersionReglages  = 3             # voir Update-Reglages
$EntropieDpapi    = [System.Text.Encoding]::UTF8.GetBytes('InstallationPC')   # meme valeur dans scripts\_commun.ps1

$script:Secrets       = @()         # mots de passe a masquer dans les journaux pendant l'execution
$script:Execution     = $null       # execution en cours, voir Start-Execution
$script:LignesConsole = New-Object System.Collections.Generic.List[object]
$script:Ui            = $null
$script:Minuteur      = $null
$script:Mutex         = $null
$script:MutexMachine  = $null
$script:ErreurEtat    = $null
$script:PhaseVue      = 0
$script:AbandonDemande = $false
$script:RemplissageListe = $false    # la liste est remplie par le programme, pas cochee a la main
$script:DoubleClic     = $false
$script:CaseHumaine    = $false    # vrai apres un clic ou une touche dans la liste

# ---------------------------------------------------------------- Session courante
function Get-InfoSession {
    $identite = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object System.Security.Principal.WindowsPrincipal($identite)
    $sid = $identite.User.Value
    $local = [Environment]::UserDomainName -eq [Environment]::MachineName
    # Avec l'UAC, le groupe Administrateurs est absent de Groups mais present dans Claims
    $membre = @($identite.Claims | ForEach-Object { $_.Value }) -contains 'S-1-5-32-544'
    @{
        Sid         = $sid
        Nom         = '{0}\{1}' -f [Environment]::UserDomainName, [Environment]::UserName
        Local       = $local
        Integre     = $local -and $sid.EndsWith('-500')
        MembreAdmin = $membre
        Eleve       = $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
    }
}

# ---------------------------------------------------------------- Phases sautees
function Test-PhaseSautee([int]$Phase) {
    if (-not $script:Etat -or -not $script:Etat['Sautees']) { return $false }
    return [bool]$script:Etat['Sautees']["$Phase"]
}

# Sans phase 2, pas de domaine : les phases 3 et 4 acceptent tout administrateur. Le controle final seul aussi.
function Test-SessionLibre([int]$Phase) {
    return (($Phase -ge 3 -and (Test-PhaseSautee 2)) -or ($Phase -eq 4 -and (Test-PhaseSautee 4)))
}

function Get-TitreSession([int]$Phase) {
    if (Test-SessionLibre $Phase) { return (T 'session_libre') }
    return (T "session_$Phase")
}

# Phase a faire apres celle-ci. La phase 4 vient toujours, meme sautee : il lui reste le controle final.
function Get-PhaseSuivante([int]$Phase) {
    for ($p = $Phase + 1; $p -lt 4; $p++) { if (-not (Test-PhaseSautee $p)) { return $p } }
    return 4
}

# Phase commencee, finie ou depassee : sa case ne change plus
function Test-PhaseVerrouillee([int]$Phase) {
    if ($script:ErreurEtat -or $script:Etat.Termine -or $script:Etat.Sessions.Contains("$Phase")) { return $true }
    if ($Phase -ge [int]$script:Etat.Phase) { return $false }
    return (-not (Test-PhaseSautee $Phase) -or @($script:Etat.Sessions.Keys | Where-Object { [int]$_ -gt $Phase }).Count -gt 0)
}

# Etape a ne pas lancer : decochee, ou dans une phase sautee. Le controle final se fait toujours.
function Test-Exclue([int]$Phase, $Etape) {
    return ((Test-Decochee $Phase $Etape) -or ((Test-PhaseSautee $Phase) -and $Etape.Id -ne $IdControle))
}

# Mots de passe utiles a cette phase et aux suivantes
function Get-IdentifiantsUtiles([int]$Phase) {
    if (@($Phases | Where-Object { Test-PhaseSautee $_.Id }).Count -eq 0) { return $NomsIdentifiants }
    $utiles = @($Phases | Where-Object { $_.Id -eq $Phase -or ($_.Id -gt $Phase -and -not (Test-PhaseSautee $_.Id)) } | ForEach-Object { $_.Identifiants })
    return $NomsIdentifiants | Where-Object { $utiles -contains $_ }
}

function Set-PhaseCochee([int]$Phase, [bool]$Cochee) {
    if (-not $script:Session.Eleve) { [void](Show-Msg (T 'droits_requis') -Warn); return }
    try {
        if (-not $script:Execution) {   # une autre session a pu avancer
            $vue = $script:PhaseVue
            Import-Etat
            $script:PhaseVue = $vue
        }
        if (Test-PhaseVerrouillee $Phase) { Update-Affichage; if (-not $script:ErreurEtat) { [void](Show-Msg (T 'saut_verrou' $Phase)) }; return }
        if ((Test-PhaseSautee $Phase) -ne $Cochee) { Update-Affichage; return }
        if (-not $Cochee) {
            $noms = @(Get-Etapes $Phase | Where-Object { $_.Id -ne $IdControle -and -not $_.AutreWindows -and -not $_.Facultative -and -not $_.Toujours } | ForEach-Object { $_.Titre }) -join ', '
            $texte = (T 'saut_etapes' $noms), (T "saut_risque_$Phase"), (T 'saut_aide') -join "`r`n`r`n"
            if ((Show-Danger (T 'saut_titre' $Phase) $texte @(T 'saut_action')) -ne 0) { return }
            if (Test-PhaseVerrouillee $Phase) { Update-Affichage; [void](Show-Msg (T 'saut_verrou' $Phase)); return }   # commencee pendant la question
        }
        $courante = [int]$script:Etat.Phase
        $deplacer = $Phase -eq $courante
        if ($Cochee) { $deplacer = $Phase -lt $courante }
        if ($deplacer -and $script:Execution) { [void](Show-Msg (T 'deja_en_cours') -Warn); return }   # etape relancee seule
        if (-not $script:Etat.Contains('Sautees')) { $script:Etat['Sautees'] = [ordered]@{} }   # avancement d'une ancienne version
        $cle = 'log_phase_cochee'
        if ($Cochee) { $script:Etat['Sautees'].Remove("$Phase") } else { $script:Etat['Sautees']["$Phase"] = $true; $cle = 'log_phase_sautee' }
        if ($deplacer) {
            $script:Etat.Phase = $Phase
            if (-not $Cochee) { $script:Etat.Phase = Get-PhaseSuivante $Phase }
            $script:PhaseVue = [int]$script:Etat.Phase
        }
        Save-Etat
        $niveau = 'ATTENTION'
        if ($Cochee) { $niveau = 'INFO' }
        Write-Journal $niveau (T $cle $Phase, $script:Session.Nom)
        if ($deplacer -and [int]$script:Etat.Phase -eq 4) { Clear-Identifiants }   # plus aucune phase n'en a besoin
        Update-Affichage
    } catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn) }
}

# La session courante est-elle celle attendue par la phase ?
function Test-SessionPhase([int]$Phase, $Session) {
    if (Test-SessionLibre $Phase) { return $Session.MembreAdmin }
    switch ($Phases[$Phase - 1].Session) {
        'locale'  { return ($Session.Local -and $Session.MembreAdmin -and -not $Session.Integre) }
        'admin'   { return $Session.Integre }
        'domaine' { return (-not $Session.Local -and $Session.MembreAdmin) }
    }
    return $false
}

# ---------------------------------------------------------------- Etat sur le disque
function Get-Horodatage { (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') }

function ConvertTo-Dictionnaire($Objet) {
    if ($Objet -is [System.Management.Automation.PSCustomObject]) {
        $table = [ordered]@{}
        foreach ($prop in $Objet.PSObject.Properties) { $table[$prop.Name] = ConvertTo-Dictionnaire $prop.Value }
        return $table
    }
    return $Objet
}

function Get-CheminEtat { Join-Path $script:DataDir 'etat.json' }

function New-EtatMachine {
    [ordered]@{
        Version   = $Version
        Phase     = 1
        Termine   = $false
        Abandonne = $false          # preparation abandonnee ; l'avancement est garde pour pouvoir reprendre
        Suspendue = $false          # pas de reprise automatique apres une etape forcee
        Securise  = $false
        Tache     = ''
        Sessions  = [ordered]@{}
        Sautees   = [ordered]@{}    # phases decochees : '2' = $true
        CompteDomaine = [ordered]@{ Domaine = ''; Compte = '' }   # dernier compte saisi, jamais son mot de passe
        Etapes    = [ordered]@{}
    }
}

# Lit un etat, ou sa sauvegarde s'il est illisible. $null si aucun fichier n'existe.
function Read-Etat([string]$Chemin) {
    $existe = $false
    foreach ($fichier in @($Chemin, "$Chemin.bak")) {
        if (-not (Test-Path -LiteralPath $fichier)) { continue }
        $existe = $true
        try {
            $etat = ConvertTo-Dictionnaire (Read-Json $fichier)
            if ($etat -is [System.Collections.IDictionary] -and $etat.Contains('Etapes') -and $etat.Contains('Phase')) { return $etat }
        } catch { }
    }
    # Ne jamais repartir de zero en silence : la phase 1 serait rejouee
    if ($existe) { throw (T 'etat_illisible' $Chemin) }
    return $null
}

# Ecriture atomique : une coupure de courant laisse toujours un fichier complet
function Write-Etat([string]$Chemin, $Etat) {
    [void][System.IO.Directory]::CreateDirectory((Split-Path -Parent $Chemin))
    $temp = "$Chemin.tmp"
    $octets = $Utf8.GetBytes(($Etat | ConvertTo-Json -Depth 6))
    $flux = New-Object System.IO.FileStream($temp, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write)
    try { $flux.Write($octets, 0, $octets.Length); $flux.Flush($true) } finally { $flux.Dispose() }
    if (Test-Path -LiteralPath $Chemin) { [System.IO.File]::Replace($temp, $Chemin, "$Chemin.bak") }
    else { [System.IO.File]::Move($temp, $Chemin) }
}

function Import-Etat {
    $script:ErreurEtat = $null
    $script:Etat = $null
    try { $script:Etat = Read-Etat (Get-CheminEtat) } catch { $script:ErreurEtat = $_.Exception.Message }
    if (-not $script:Etat) { $script:Etat = New-EtatMachine }
    $script:PhaseVue = [int]$script:Etat.Phase
}

function Save-Etat {
    if ($script:ErreurEtat) { throw $script:ErreurEtat }
    Write-Etat (Get-CheminEtat) $script:Etat
}

# Fiche d'une etape dans l'etat (creee au besoin)
function Get-Fiche([int]$Phase, [string]$Id) {
    $etapes = $script:Etat.Etapes
    $cle = "$Phase/$Id"
    if (-not $etapes.Contains($cle)) {
        $etapes[$cle] = [ordered]@{ Statut = 'attente'; Essais = 0; Debut = ''; Fin = ''; Duree = 0; Code = $null; Message = ''; Compte = ''; Journal = ''; Refus = 0; Forcee = 0 }
    }
    return $etapes[$cle]
}

# ---------------------------------------------------------------- Etapes (scripts)
# En-tete lu dans les 30 premieres lignes :
#   # Titre       : texte affiche
#   # Si erreur   : arreter (defaut) ou continuer
#   # Delai       : minutes avant arret force (defaut 60, 0 = illimite)
#   # Essais      : lancements avant blocage, reprises comprises (defaut : EssaisMax)
#   # Questions   : oui si l'etape a des questions, posees au debut de la phase
#   # Windows     : 10 ou 11 si l'etape ne concerne que ce Windows. Sur l'autre, elle est decochee d'office.
#   # Cochee      : non pour une etape facultative, decochee tant que personne ne la coche
function Get-NumeroWindows { if ([Environment]::OSVersion.Version.Build -ge 22000) { return '11' }; return '10' }

function Get-DossierScripts([string]$Programme = (Split-Path -Parent $SelfPath)) { Join-Path (Join-Path $Programme $DataFolderName) 'scripts' }
function Get-DossierEtapes([int]$Phase) { Join-Path (Get-DossierScripts) "phase$Phase" }

function Get-Etapes([int]$Phase) {
    $dossier = Get-DossierEtapes $Phase
    if (-not (Test-Path -LiteralPath $dossier)) { return }
    $fichiers = @(Get-ChildItem -LiteralPath $dossier -Filter '*.ps1' -File | Where-Object { $_.Name -notlike '_*' } | Sort-Object Name)
    if ($Phase -eq 4) {   # le controle final passe toujours en dernier, quels que soient les numeros des etapes
        $controle = Join-Path (Split-Path -Parent $dossier) "$IdControle.ps1"
        if (Test-Path -LiteralPath $controle) { $fichiers += Get-Item -LiteralPath $controle }
    }
    $windows = Get-NumeroWindows
    foreach ($fichier in $fichiers) {
        $etape = @{ Id = $fichier.BaseName; Chemin = $fichier.FullName; Titre = $fichier.BaseName; Continuer = $false; Delai = 60; Essais = [int]$script:Cfg.EssaisMax; Questions = $false; AutreWindows = $false; Facultative = $false; Toujours = $false }
        foreach ($ligne in (Get-Content -LiteralPath $fichier.FullName -TotalCount 30 -Encoding UTF8)) {
            if ($ligne -notmatch '^\s*#\s*(Titre|Si erreur|Delai|Essais|Questions|Windows|Cochee|Phase sautee)\s*:\s*(.+?)\s*$') { continue }
            $valeur = $Matches[2]
            switch ($Matches[1]) {
                'Titre'     { $etape.Titre = $valeur }
                'Si erreur' { $etape.Continuer = $valeur -eq 'continuer' }
                'Delai'     { $minutes = 0; if ([int]::TryParse($valeur, [ref]$minutes) -and $minutes -ge 0) { $etape.Delai = $minutes } }
                'Questions' { $etape.Questions = $valeur -eq 'oui' }
                'Phase sautee' { $etape.Toujours = $valeur -eq 'executer' }
                'Windows'   { $etape.AutreWindows = @('10', '11') -contains $valeur -and $valeur -ne $windows }
                'Cochee'    { $etape.Facultative = $valeur -eq 'non' }
                'Essais'    { $nombre = 0; if ([int]::TryParse($valeur, [ref]$nombre) -and $nombre -gt 0) { $etape.Essais = $nombre } }
            }
        }
        $etape
    }
}

# Case d'une etape : le choix de l'utilisateur, sinon cochee sauf si elle est facultative ou pour l'autre Windows
function Test-Decochee([int]$Phase, $Etape) {
    $fiche = Get-Fiche $Phase $Etape.Id
    if ($fiche.Contains('Decochee')) { return [bool]$fiche['Decochee'] }
    return $Etape.AutreWindows -or $Etape.Facultative
}

# Premiere etape cochee et non terminee de la phase, ou $null
function Get-EtapeSuivante([int]$Phase) {
    foreach ($etape in @(Get-Etapes $Phase)) {
        $fiche = Get-Fiche $Phase $etape.Id
        if (-not (Test-Exclue $Phase $etape) -and $StatutsFinis -notcontains $fiche.Statut) { return $etape }
    }
    return $null
}

# Etapes a lancer d'abord en mode questions. Le script decide lui-meme s'il a encore quelque chose a demander.
function Get-EtapesAInterroger([int]$Phase) {
    foreach ($etape in @(Get-Etapes $Phase)) {
        $fiche = Get-Fiche $Phase $etape.Id
        if ($etape.Questions -and -not (Test-Exclue $Phase $etape) -and $StatutsFinis -notcontains $fiche.Statut) { $etape }
    }
}

# Reponses ecrites par les etapes, un fichier chacune, voir Save-Reponse dans scripts\_commun.ps1
function Get-DossierReponses { Join-Path $script:DataDir 'reponses' }

# Oublie la reponse d'une etape : sa question sera reposee
function Clear-Reponse([int]$Phase, [string]$Id) {
    $fichier = Join-Path (Get-DossierReponses) "phase$($Phase)_$Id.json"
    if (Test-Path -LiteralPath $fichier) { Remove-Item -LiteralPath $fichier -Force -ErrorAction Stop }
}

# Etapes decochees et pas encore faites. Celles de l'autre Windows et les facultatives n'ont pas a etre faites.
function Get-EtapesDecochees([int]$Phase) {
    if (Test-PhaseSautee $Phase) { return }   # deja accepte
    foreach ($etape in @(Get-Etapes $Phase)) {
        $fiche = Get-Fiche $Phase $etape.Id
        if (-not $etape.AutreWindows -and -not $etape.Facultative -and (Test-Decochee $Phase $etape) -and $StatutsFinis -notcontains $fiche.Statut) { $etape }
    }
}

# Case d'une etape. Possible aussi pendant une execution : le choix compte des l'etape suivante.
function Set-EtapeCochee([int]$Phase, [string]$Id, [bool]$Cochee) {
    if (-not $script:Session.Eleve) { [void](Show-Msg (T 'droits_requis') -Warn); return }
    try {
        if (-not $script:Execution) { Import-Etat }   # une autre session a pu avancer
        $script:PhaseVue = $Phase                     # Import-Etat revient a la phase en cours
        $etape = @(Get-Etapes $Phase) | Where-Object { $_.Id -eq $Id } | Select-Object -First 1
        if (-not $etape -or (Test-Decochee $Phase $etape) -ne $Cochee) { return }
        $fiche = Get-Fiche $Phase $Id
        $fiche['Decochee'] = -not $Cochee
        if (-not $Cochee) { Clear-Reponse $Phase $Id }   # pour pouvoir changer d'avis
        Save-Etat
        $cle = 'log_decochee'
        if ($Cochee) { $cle = 'log_cochee' }
        Write-Journal 'INFO' (T $cle $script:Session.Nom) $Id
    } catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn) }
}

# Traduit la fin d'un script en resultat. Aucun effet de bord.
#   Statut      : statut final de l'etape
#   Redemarrer  : un redemarrage est necessaire
#   Bloquant    : l'execution doit s'arreter
function Resolve-Resultat([int]$Code, [int]$NbAlertes, [string]$Message, [string]$Arret, [bool]$Continuer) {
    $resultat = @{ Statut = 'ok'; Redemarrer = $false; Bloquant = $false; Message = $Message }
    if ($Arret -eq 'stop') {
        $resultat.Statut = 'interrompue'
        $resultat.Message = T 'msg_interrompue'
        return $resultat
    }
    if ($Arret -ne 'delai') {
        if ($Code -eq $CodeRefus) { $resultat.Statut = 'erreur'; $resultat.Bloquant = $true; $resultat.Message = T 'msg_refus'; return $resultat }
        if ($CodesRedemarrage -contains $Code) { $resultat.Redemarrer = $true }
        if ($Code -eq 0 -or $resultat.Redemarrer) {
            if ($NbAlertes -gt 0) { $resultat.Statut = 'avertissement' }
            return $resultat
        }
        if ($Code -eq $CodeAvertissement) { $resultat.Statut = 'avertissement'; return $resultat }
        if ($Code -eq $CodeIgnoree) { $resultat.Statut = 'ignoree'; return $resultat }
        if ($Code -eq $CodeReprise) { $resultat.Statut = 'reprise'; $resultat.Redemarrer = $true; return $resultat }
        if (-not $Message) { $resultat.Message = T 'msg_code' $Code }
    } else {
        $resultat.Message = T 'msg_delai'
    }
    if ($Continuer) { $resultat.Statut = 'avertissement' }
    else { $resultat.Statut = 'erreur'; $resultat.Bloquant = $true }
    return $resultat
}

# ---------------------------------------------------------------- Journal
function Get-DossierJournaux { Join-Path $script:DataDir 'journaux' }

# Niveaux : DEBUG, INFO, OK, ATTENTION, ERREUR. Tout va dans le fichier ; DEBUG n'est affiche qu'en mode detaille.
function Write-Journal([string]$Niveau, [string]$Texte, [string]$Etape = '') {
    $ligne = '{0} [{1,-9}] [{2}] {3}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss.fff'), $Niveau, $script:Session.Nom, $Texte
    if ($Etape) { $ligne = '{0} [{1,-9}] [{2}] [{3}] {4}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss.fff'), $Niveau, $script:Session.Nom, $Etape, $Texte }
    try {
        $dossier = Get-DossierJournaux
        [void][System.IO.Directory]::CreateDirectory($dossier)
        [System.IO.File]::AppendAllText((Join-Path $dossier 'journal.log'), "$ligne`r`n", $Utf8Bom)
        if ($script:Execution -and $script:Execution.Journal) {
            [System.IO.File]::AppendAllText($script:Execution.Journal, "$ligne`r`n", $Utf8Bom)
        }
    } catch { }   # le journal ne doit jamais bloquer la preparation
    if ($Niveau -eq 'DEBUG' -and -not $script:Cfg.JournalDetaille) { return }
    Add-LigneConsole $Niveau ('{0} {1}' -f (Get-Date).ToString('HH:mm:ss'), $Texte)
}

# Recharge la fin du journal, pour retrouver le contexte apres un redemarrage
function Import-FinJournal {
    try {
        $fichier = Join-Path (Get-DossierJournaux) 'journal.log'
        if (-not (Test-Path -LiteralPath $fichier)) { return }
        foreach ($ligne in (Get-Content -LiteralPath $fichier -Tail 150 -Encoding UTF8)) {
            if ($ligne -notmatch '^\S+ (\d\d:\d\d:\d\d)\.\d+ \[(\w+)\s*\] (.*)$') { continue }
            if ($Matches[2] -eq 'DEBUG' -and -not $script:Cfg.JournalDetaille) { continue }
            $texte = '{0} {1}' -f $Matches[1], $Matches[3]
            $script:LignesConsole.Add(@{ Niveau = $Matches[2]; Texte = $texte })
        }
    } catch { }
}

# ---------------------------------------------------------------- Redemarrage en attente
# Une cle de registre volatile disparait au vrai redemarrage : pas de date a comparer
function Set-RedemarrageRequis {
    $cle = [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey($ClePending, [Microsoft.Win32.RegistryKeyPermissionCheck]::Default, [Microsoft.Win32.RegistryOptions]::Volatile)
    if ($cle) { $cle.Dispose() }
}

function Test-RedemarrageRequis {
    $cle = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($ClePending)
    if ($cle) { $cle.Dispose(); return $true }
    return $false
}

function Restart-Poste {
    Write-Journal 'INFO' (T 'log_redemarrage')
    Start-Process -FilePath "$env:SystemRoot\System32\shutdown.exe" -ArgumentList '/r /t 3' -WindowStyle Hidden
}

function Exit-Session {
    Write-Journal 'INFO' (T 'log_deconnexion')
    Start-Process -FilePath "$env:SystemRoot\System32\shutdown.exe" -ArgumentList '/l' -WindowStyle Hidden
}

# ---------------------------------------------------------------- Alertes
function Show-FenetrePrincipale {
    if ($script:MainForm -and (-not $script:MainForm.Visible -or $script:MainForm.WindowState -eq 'Minimized')) { Restore-MainWindow }
}

# ---------------------------------------------------------------- Sonnerie
# Une fenetre attend quelqu'un : un son de Windows tourne en boucle jusqu'a sa fermeture,
# ou jusqu'a ce que quelqu'un touche la souris ou le clavier. Il reprend apres 1 minute sans action.
# Le programme est le seul a sonner. Une etape signale sa fenetre par une ligne [SONNERIE], voir _commun.ps1.
# Le son vit dans le processus du programme : programme ferme ou plante, il s'arrete aussi.
$script:Lecteur        = $null    # son en cours
$script:AttenteVue     = $false   # fenetre deja la au passage precedent
$script:FenetreSuivie  = $null
$script:ReposVoulu     = 10       # secondes sans souris ni clavier avant de sonner
$script:ActionVue      = 0        # derniere action connue quand le son a demarre
$ReposReprise          = 60       # le son coupe par quelqu'un reprend apres ce temps
$script:FinEssai       = $null
$script:Essai          = $null    # son joue une fois
$script:VolumeChange   = $false   # curseur deplace, pas encore applique
$script:VolumeDepart   = $null
$TitresSansSonnerie    = @('options_titre', 'settings_title', 'updates')   # ouvertes pour regler quelque chose, rien a valider

function Get-Sonneries {
    $dossier = Join-Path $env:SystemRoot 'Media'
    foreach ($nom in @('Ring', 'Alarm')) {
        foreach ($i in 1..10) {
            $fichier = '{0}{1:00}.wav' -f $nom, $i
            if (Test-Path -LiteralPath (Join-Path $dossier $fichier)) { $fichier }
        }
    }
}

# Curseur s'il a servi, sinon rubrique Sonnerie de reglages.json : celui du PC, puis celui du depot. 25 % sans reglage.
function Get-VolumeSonnerie {
    $volume = [int]$script:Cfg.VolumeSonnerie
    if ($volume -lt 0) {
        if ($null -eq $script:VolumeDepart) {
            $script:VolumeDepart = 25
            $dossier = Split-Path -Parent $SelfPath
            foreach ($fichier in @((Join-Path $dossier 'reglages.json'), (Join-Path (Get-DossierScripts) 'reglages.json'))) {
                try {
                    if (-not (Test-Path -LiteralPath $fichier)) { continue }
                    $reglage = (Read-Json $fichier).Sonnerie
                    if ($reglage -and $null -ne $reglage.Volume) { $script:VolumeDepart = [int]$reglage.Volume; break }
                } catch { }   # illisible : les etapes le signaleront
            }
        }
        $volume = $script:VolumeDepart
    }
    return [math]::Max(0, [math]::Min(100, $volume))
}

# Sans le fichier choisi, un autre ; sans aucun fichier, pas de son
function Start-Sonnerie([switch]$UneFois) {
    Stop-Sonnerie
    try {
        $fichiers = @(Get-Sonneries)
        if (-not $fichiers) { return }
        $nom = $fichiers[0]
        if ($fichiers -contains $script:Cfg.SonnerieFichier) { $nom = $script:Cfg.SonnerieFichier }
        # Volume applique au son lui-meme : celui de Windows et ceux des autres programmes ne bougent pas
        $octets = [System.IO.File]::ReadAllBytes((Join-Path $env:SystemRoot "Media\$nom"))
        [OutilsSon]::Baisser($octets, (Get-VolumeSonnerie))
        $lecteur = New-Object System.Media.SoundPlayer (New-Object System.IO.MemoryStream(, $octets))
        if ($UneFois) { $lecteur.Play(); $script:Essai = $lecteur }   # garde en memoire pendant la lecture
        else { $lecteur.PlayLooping(); $script:Lecteur = $lecteur }
    } catch { }   # PC sans son : rien
}

function Stop-Sonnerie {
    if (-not $script:Lecteur) { return }
    try { $script:Lecteur.Stop(); $script:Lecteur.Dispose() } catch { }
    $script:Lecteur = $null
}

# Fenetre du programme a valider, ou rien
function Get-FenetreAValider {
    $titres = @($TitresSansSonnerie | ForEach-Object { "$AppName - $(T $_)" })
    return @([System.Windows.Forms.Application]::OpenForms) |
        Where-Object { $_.Modal -and $_.ControlBox -and $titres -notcontains $_.Text } | Select-Object -Last 1
}

# Fenetre d'une etape ouverte ou fermee. Le son s'arrete tout de suite, meme si une autre fenetre suit.
function Set-AttenteEtape([bool]$Attend) {
    $script:Execution.Attend = $Attend
    if ($Attend) { return }
    Stop-Sonnerie
    $script:AttenteVue = $false
}

function Test-EtapeAttend {
    $run = $script:Execution
    return [bool]($run -and $run.Proc -and $run.Attend -and -not $run.Proc.HasExited)
}

# Curseur lache : garder le volume et le faire entendre
function Complete-Volume {
    if (-not $script:VolumeChange -or [System.Windows.Forms.Control]::MouseButtons -eq 'Left') { return }
    $script:VolumeChange = $false
    Save-Config
    if (-not $script:Cfg.Sonnerie) { return }
    Start-Sonnerie -UneFois
    $script:FinEssai = [DateTime]::UtcNow.AddSeconds(2)
}

# Derniere action a la souris ou au clavier : Windows donne seulement son heure, jamais les touches
function Get-DerniereAction { try { return [OutilsSon]::DerniereAction() } catch { return 0 } }
function Get-Repos { try { return [OutilsSon]::Repos() } catch { return 0 } }   # secondes sans action

function Update-Sonnerie {
    Complete-Volume
    if ($script:FinEssai -and [DateTime]::UtcNow -gt $script:FinEssai) {
        $script:FinEssai = $null
        if (-not $script:Lecteur -and $script:Essai) { try { $script:Essai.Stop() } catch { } }
    }
    $fenetre = Get-FenetreAValider
    $attente = [bool]$fenetre -or (Test-EtapeAttend)
    if ($fenetre -and $fenetre -ne $script:FenetreSuivie) {
        $script:FenetreSuivie = $fenetre
        $fenetre.Add_FormClosed({ Stop-Sonnerie })   # sans attendre le prochain passage
    }
    if ($attente -and -not $script:AttenteVue) {
        # Quelqu'un est deja au travail sur le PC : rien ne sonne tant qu'il y est
        $script:ReposVoulu = 10
        if ((Get-Repos) -lt $script:ReposVoulu) { $script:ReposVoulu = $ReposReprise }
    } elseif (-not $attente -or -not $script:Cfg.Sonnerie) {
        Stop-Sonnerie
    } elseif ($script:Lecteur) {
        if ((Get-DerniereAction) -ne $script:ActionVue) { Stop-Sonnerie; $script:ReposVoulu = $ReposReprise }   # souris ou clavier touche
    } elseif ((Get-Repos) -ge $script:ReposVoulu) {
        $script:ActionVue = Get-DerniereAction
        Start-Sonnerie
    }
    $script:AttenteVue = $attente
}

function Switch-Sonnerie {
    $script:Cfg.Sonnerie = -not $script:Cfg.Sonnerie
    $script:ReposVoulu = $ReposReprise   # quelqu'un vient de cliquer
    Update-BoutonSon
    Update-Sonnerie
    Save-Config
}

# Coupe, le son le reste malgre les redemarrages, jusqu'a la fin de la phase 4
function Reset-Son {
    if ($script:Etat.Termine -and -not $script:Cfg.Sonnerie) { Switch-Sonnerie }
}

function Update-BoutonSon {
    $bouton = $script:BoutonSon
    if (-not $bouton -or $bouton.IsDisposed) { return }
    $cle = 'son_remettre'; $code = 0xE74F; $couleur = $script:Pal.Caution
    if ($script:Cfg.Sonnerie) { $cle = 'son_couper'; $code = 0xE767; $couleur = $script:Pal.Text }
    $bouton.AccessibleName = T $cle
    $script:BulleSon.SetToolTip($bouton, (T $cle))
    $script:CurseurSon.Invalidate()
    # Icone de Windows 10 et 11, comme dans les fenetres des etapes
    $taille = S 18
    $image = New-Object System.Drawing.Bitmap($taille, $taille)
    $dessin = [System.Drawing.Graphics]::FromImage($image)
    $dessin.TextRenderingHint = 'AntiAliasGridFit'
    $police = New-Object System.Drawing.Font('Segoe MDL2 Assets', [single]($taille * 0.8), [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $pinceau = New-Object System.Drawing.SolidBrush($couleur)
    $dessin.DrawString([string][char]$code, $police, $pinceau, 0, (S 2))
    foreach ($objet in @($pinceau, $police, $dessin)) { $objet.Dispose() }
    $ancienne = $bouton.Image
    $bouton.Image = $image
    if ($ancienne) { $ancienne.Dispose() }
}

# Curseur du volume, de 5 en 5
function New-CurseurSon($Form, [int]$X, [int]$Y) {
    $curseur = New-Zone $Form $X $Y 110 30
    $curseur.BackColor = $script:Pal.Back
    $curseur.Cursor = 'Hand'
    $curseur.Add_Paint({
        $marge = S 8
        $haut = S 4
        $large = $this.Width - 2 * $marge
        $y = [int](($this.Height - $haut) / 2)
        $plein = [int]($large * (Get-VolumeSonnerie) / 100)
        $couleur = $script:Pal.Muted
        if ($script:Cfg.Sonnerie) { $couleur = $script:Pal.Accent }
        $fond = New-Object System.Drawing.SolidBrush($script:Pal.ControlHover)
        $pinceau = New-Object System.Drawing.SolidBrush($couleur)
        $_.Graphics.SmoothingMode = 'AntiAlias'
        $_.Graphics.FillRectangle($fond, $marge, $y, $large, $haut)
        $_.Graphics.FillRectangle($pinceau, $marge, $y, $plein, $haut)
        $rond = S 12
        $_.Graphics.FillEllipse($pinceau, $marge + $plein - [int]($rond / 2), [int](($this.Height - $rond) / 2), $rond, $rond)
        $fond.Dispose()
        $pinceau.Dispose()
    })
    $curseur.Add_MouseDown({ if ($_.Button -eq 'Left') { Set-VolumeSouris } })
    $curseur.Add_MouseMove({ if ($_.Button -eq 'Left') { Set-VolumeSouris } })
    return $curseur
}

function Set-VolumeSouris {
    $curseur = $script:CurseurSon
    $marge = S 8
    $part = ($curseur.PointToClient([System.Windows.Forms.Control]::MousePosition).X - $marge) / ($curseur.Width - 2 * $marge)
    $volume = [int][math]::Max(0, [math]::Min(100, 5 * [math]::Round(20 * $part)))
    $script:VolumeChange = $true
    if ($volume -eq [int]$script:Cfg.VolumeSonnerie) { return }
    $script:Cfg.VolumeSonnerie = $volume
    $script:BulleSon.SetToolTip($curseur, (T 'son_volume' $volume))
    $curseur.Refresh()
}

# Une fenetre a valider bloque la fenetre principale. Windows signale quand meme la souris (WM_SETCURSOR, HTERROR) :
# le bouton du son et son curseur restent ainsi utilisables, et eux seuls.
function Register-ClicBloque($Form, $Bouton, $Curseur) {
    try {
        if (-not ('ClicBloque' -as [type])) {
            Add-Type -ReferencedAssemblies 'System.Windows.Forms', 'System.Drawing' -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public class ClicBloque : NativeWindow {
    public Control Bouton, Curseur;
    public event EventHandler Clic, Glisse;
    static bool Dessus(Control c) {
        return c != null && c.IsHandleCreated && c.RectangleToScreen(c.ClientRectangle).Contains(Control.MousePosition);
    }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x20 && (m.LParam.ToInt64() & 0xFFFF) == 0xFFFE) {
            long souris = (m.LParam.ToInt64() >> 16) & 0xFFFF;
            bool clic = souris == 0x201 || souris == 0x203;
            bool glisse = souris == 0x200 && Control.MouseButtons == MouseButtons.Left;
            EventHandler action = null;
            if (clic && Dessus(Bouton)) action = Clic;
            else if ((clic || glisse) && Dessus(Curseur)) action = Glisse;
            if (action != null) {
                action(this, EventArgs.Empty);
                m.Result = (IntPtr)1;
                return;
            }
        }
        base.WndProc(ref m);
    }
}
public static class Eveil {
    [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint etat);
    // Continu + ecran + systeme. Windows l'annule seul a la fin du processus, meme apres un plantage.
    public static void Garder() { SetThreadExecutionState(0x80000003); }
}
public static class OutilsSon {
    [StructLayout(LayoutKind.Sequential)] struct Info { public uint Taille; public uint Heure; }
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref Info info);

    public static long DerniereAction() {
        Info info = new Info();
        info.Taille = 8;
        if (!GetLastInputInfo(ref info)) throw new InvalidOperationException();
        return info.Heure;
    }
    public static long Repos() { return unchecked((uint)Environment.TickCount - (uint)DerniereAction()) / 1000; }

    // Baisse un fichier .wav 16 bits en memoire. Un autre format reste tel quel.
    public static void Baisser(byte[] wav, int volume) {
        bool seize = false;
        for (int i = 12; i + 8 <= wav.Length; ) {
            string nom = System.Text.Encoding.ASCII.GetString(wav, i, 4);
            int taille = BitConverter.ToInt32(wav, i + 4);
            int debut = i + 8;
            if (taille < 0) return;
            if (nom == "fmt ") seize = BitConverter.ToInt16(wav, debut + 14) == 16;
            if (nom == "data") {
                if (!seize) return;
                int fin = (int)Math.Min((long)wav.Length, (long)debut + taille) - 1;
                for (int k = debut; k < fin; k += 2) {
                    int v = (short)(wav[k] | wav[k + 1] << 8) * volume / 100;
                    wav[k] = (byte)v;
                    wav[k + 1] = (byte)(v >> 8);
                }
                return;
            }
            i = debut + taille + (taille & 1);
        }
    }
}
'@
        }
        $script:ClicBloque = New-Object ClicBloque
        $script:ClicBloque.Bouton = $Bouton
        $script:ClicBloque.Curseur = $Curseur
        $script:ClicBloque.Add_Clic({ Switch-Sonnerie })
        $script:ClicBloque.Add_Glisse({ Set-VolumeSouris })
        if ($Form.IsHandleCreated) { $script:ClicBloque.AssignHandle($Form.Handle) }
        $Form.Add_HandleCreated({ $script:ClicBloque.ReleaseHandle(); $script:ClicBloque.AssignHandle($this.Handle) })
    } catch { }   # le bouton marche quand meme quand rien ne bloque la fenetre
}

# Gros avertissement : bandeau rouge et case a cocher avant de pouvoir valider.
# Retourne le numero de l'action choisie (0 ou 1), ou -1 si annule. Entree et Echap annulent.
function Show-Danger([string]$Titre, [string]$Texte, [string[]]$Actions) {
    Show-FenetrePrincipale
    $form = New-BaseForm "$AppName - $(T 'danger_titre')" 580 300
    $form.MinimizeBox = $false
    $form.TopMost = $true
    $bandeau = New-Zone $form 0 0 580 60
    $bandeau.BackColor = $script:Pal.Warning
    $entete = New-Label $bandeau ('{0}  {1}' -f [char]0x26A0, $Titre) 16 15 548 32 -Title
    $entete.ForeColor = $script:Pal.Back
    $corps = New-Label $form $Texte 16 76 548 20
    $corps.AutoEllipsis = $false
    $corps.MaximumSize = New-Object System.Drawing.Size((S 548), 0)
    $corps.AutoSize = $true
    $y = 76 + [int][math]::Ceiling($corps.PreferredHeight / $DpiScale) + 16
    $compris = New-Check $form (T 'danger_compris') 16 $y 548 $false
    $compris.ForeColor = $script:Pal.Warning
    $y += 40
    $resultats = @('Yes', 'Retry')
    $boutons = @()
    $x = 564
    for ($i = $Actions.Count - 1; $i -ge 0; $i--) {
        $x -= 176
        $bouton = New-Btn $form $Actions[$i] $x $y 170 34
        $bouton.DialogResult = $resultats[$i]
        $bouton.ForeColor = $script:Pal.Warning
        $bouton.FlatAppearance.BorderColor = $script:Pal.Warning
        $bouton.Enabled = $false
        $boutons += $bouton
    }
    $annuler = New-Btn $form (T 'annuler') 16 $y 110 34 -Primary
    $annuler.DialogResult = 'Cancel'
    $compris.Tag = $boutons
    $compris.Add_CheckedChanged({ foreach ($bouton in $this.Tag) { $bouton.Enabled = $this.Checked } })
    $form.AcceptButton = $annuler
    $form.CancelButton = $annuler
    $form.ActiveControl = $annuler
    $form.ClientSize = New-Object System.Drawing.Size((S 580), (S ($y + 48)))
    Show-Dialog $form
    $choix = [array]::IndexOf($resultats, [string]$form.DialogResult)
    $form.Dispose()
    return $choix
}

# Valide la fenetre avec $Resultat au bout de $Secondes. Le texte $Cle montre le temps restant. Retourne le minuteur.
function Start-CompteARebours($Form, $Label, [int]$Secondes, [string]$Cle, [string]$Resultat) {
    $minuteur = New-Object System.Windows.Forms.Timer
    $minuteur.Interval = 1000
    $minuteur.Tag = @{ Reste = $Secondes; Label = $Label; Form = $Form; Cle = $Cle; Resultat = $Resultat; Ecoule = $false }
    $Label.Text = T $Cle $Secondes
    $minuteur.Add_Tick({
        $info = $this.Tag
        $info.Reste--
        if ($info.Reste -le 0) { $this.Stop(); $info.Ecoule = $true; $info.Form.DialogResult = $info.Resultat; return }
        $info.Label.Text = T $info.Cle $info.Reste
    })
    $minuteur.Start()
    return $minuteur
}

# Quelqu'un regarde la fenetre : elle attend sa reponse
function Stop-CompteARebours($Minuteur) {
    if (-not $Minuteur -or -not $Minuteur.Enabled) { return }
    $Minuteur.Stop()
    $Minuteur.Tag.Label.Text = T 'auto_arrete'
}

# Fin d'etape avec un probleme : l'execution attend ce choix.
# Erreur : 'relancer', 'ignorer' ou 'arreter'. Avertissement : 'continuer', 'relancer' ou 'arreter'.
# En mode automatique, un avertissement sans reponse retourne 'auto' : la preparation continue. Une erreur attend toujours.
# Fermer la fenetre revient a arreter.
function Show-ChoixEtape([string]$Titre, [string]$Message, [string]$Journal, [switch]$Avertissement) {
    Show-FenetrePrincipale
    $nom = T 'blocage_titre'
    $texte = T 'blocage_etape' $Titre
    $couleur = $script:Pal.Warning
    if ($Avertissement) {
        $nom = T 'avertissement_titre'
        $texte = T 'avertissement_etape' $Titre
        $couleur = $script:Pal.Caution
    }
    $form = New-BaseForm "$AppName - $nom" 560 270
    $form.MinimizeBox = $false
    $form.TopMost = $true   # jamais cachee : elle bloque les autres fenetres
    $entete = New-Label $form $texte 16 14 528 24
    $entete.ForeColor = $couleur
    $zone = New-TextBox $form $Message 16 44 528 -ReadOnly
    $zone.Multiline = $true
    $zone.ScrollBars = 'Vertical'
    $zone.Height = S 150
    $zone.TabStop = $false
    $compteur = New-Label $form '' 16 200 528 20
    $compteur.ForeColor = $script:Pal.Caution
    $journalBtn = New-Btn $form (T 'journal') 16 226 96 32 {
        $this.FindForm().TopMost = $false   # laisser voir le Bloc-notes
        Stop-CompteARebours $this.FindForm().Tag
        Start-Process -FilePath 'notepad.exe' -ArgumentList ('"{0}"' -f $this.Tag)
    }
    $journalBtn.Tag = $Journal
    $journalBtn.Enabled = [bool]$Journal
    $arreter = New-Btn $form (T 'arreter') 156 226 110 32
    $arreter.DialogResult = 'Cancel'
    $form.CancelButton = $arreter
    if ($Avertissement) {
        $relancer = New-Btn $form (T 'relancer') 274 226 132 32
        $principal = New-Btn $form (T 'continuer') 414 226 130 32 -Primary
        $principal.DialogResult = 'OK'
    } else {
        $ignorer = New-Btn $form (T 'ignorer') 274 226 132 32
        $ignorer.DialogResult = 'Ignore'
        $relancer = New-Btn $form (T 'relancer') 414 226 130 32 -Primary
        $principal = $relancer
    }
    $relancer.DialogResult = 'Retry'
    $form.AcceptButton = $principal
    $form.ActiveControl = $principal
    $minuteur = $null
    if ($Avertissement -and $script:Cfg.ModeAuto) {
        $minuteur = Start-CompteARebours $form $compteur ([math]::Max(5, [int]$script:Cfg.DelaiAuto)) 'auto_dans' 'OK'
        $form.Tag = $minuteur
        $zone.Add_MouseDown({ Stop-CompteARebours $this.FindForm().Tag })
    }
    Show-Dialog $form
    $reponse = switch ([string]$form.DialogResult) { 'OK' { 'continuer' } 'Retry' { 'relancer' } 'Ignore' { 'ignorer' } default { 'arreter' } }
    if ($minuteur) {
        $minuteur.Stop()
        if ($minuteur.Tag.Ecoule) { $reponse = 'auto' }
        $minuteur.Dispose()
    }
    $form.Dispose()
    return $reponse
}

# Demande de redemarrage, avec compte a rebours si l'option est active
function Show-Redemarrage([string]$Complement) {
    Show-FenetrePrincipale
    $form = New-BaseForm "$AppName - $(T 'redemarrage_titre')" 460 200
    $form.MinimizeBox = $false
    $form.TopMost = $true
    $texte = T 'redemarrage_texte'
    [void](New-Label $form $texte 16 14 428 40)
    [void](New-Label $form $Complement 16 56 428 44 -Muted)
    $compteur = New-Label $form '' 16 106 428 24
    $compteur.ForeColor = $script:Pal.Caution
    $tard = New-Btn $form (T 'plus_tard') 192 152 110 32
    $tard.DialogResult = 'Cancel'
    $oui = New-Btn $form (T 'redemarrer') 310 152 134 32 -Primary
    $oui.DialogResult = 'OK'
    $form.AcceptButton = $oui
    $form.CancelButton = $tard
    $minuteur = $null
    if ($script:Cfg.RedemarrageAuto) { $minuteur = Start-CompteARebours $form $compteur ([math]::Max(5, [int]$script:Cfg.DelaiRedemarrage)) 'redemarrage_dans' 'OK' }
    Show-Dialog $form
    if ($minuteur) { $minuteur.Stop(); $minuteur.Dispose() }
    $accepte = $form.DialogResult -eq 'OK'
    $form.Dispose()
    if ($accepte) { Restart-Poste } else { Update-Affichage }
}

# ---------------------------------------------------------------- Identifiants
# Mots de passe chiffres avec la cle du PC (DPAPI), dans un dossier reserve aux administrateurs.
# Limite connue : un administrateur de ce PC peut les dechiffrer. Ils sont donc effaces a la fin de la phase 3.
function Get-DossierSecrets { Join-Path $script:DataDir 'secrets' }
function Get-CheminSecrets { Join-Path (Get-DossierSecrets) 'identifiants.json' }

function Protect-Secret([string]$Texte) {
    Import-LazyAssembly 'System.Security'
    $octets = [System.Security.Cryptography.ProtectedData]::Protect($Utf8.GetBytes($Texte), $EntropieDpapi, [System.Security.Cryptography.DataProtectionScope]::LocalMachine)
    return [Convert]::ToBase64String($octets)
}

function Unprotect-Secret([string]$Texte) {
    Import-LazyAssembly 'System.Security'
    $octets = [System.Security.Cryptography.ProtectedData]::Unprotect([Convert]::FromBase64String($Texte), $EntropieDpapi, [System.Security.Cryptography.DataProtectionScope]::LocalMachine)
    return $Utf8.GetString($octets)
}

function Protect-DossierSecrets([string]$Dossier) {
    [void][System.IO.Directory]::CreateDirectory($Dossier)
    Set-DroitsDossier $Dossier @{ 'S-1-5-18' = 'FullControl'; 'S-1-5-32-544' = 'FullControl' }
}

# Table nom -> @{ Domaine; Compte; MotDePasse }. Un identifiant absent ou illisible n'y figure pas.
function Import-Identifiants {
    $table = @{}
    if (-not (Test-Path -LiteralPath (Get-CheminSecrets))) { return $table }
    try { $json = Read-Json (Get-CheminSecrets) } catch { return $table }
    foreach ($nom in $NomsIdentifiants) {
        try {
            $motDePasse = Unprotect-Secret ([string]$json.$nom.Secret)
            $domaine = [string]$json.$nom.Domaine
            if ($motDePasse -and ($nom -ne 'Domaine' -or $domaine)) { $table[$nom] = @{ Domaine = $domaine; Compte = [string]$json.$nom.Compte; MotDePasse = $motDePasse } }
        } catch { }
    }
    return $table
}

# Dernier compte du domaine saisi. Vide pour un etat cree par une ancienne version.
function Get-CompteDomaine {
    if ($script:Etat.Contains('CompteDomaine')) { return $script:Etat.CompteDomaine }
    return @{ Domaine = ''; Compte = '' }
}

# Domaine deja ecrit dans la fenetre des identifiants : reglages.json, rubrique Domaine, Nom. Celui du PC, puis celui du depot.
function Get-DomaineReglages {
    foreach ($fichier in @((Join-Path (Get-DossierProgramme) 'reglages.json'), (Join-Path (Get-DossierScripts) 'reglages.json'))) {
        try {
            if (-not (Test-Path -LiteralPath $fichier)) { continue }
            $rubrique = (Read-Json $fichier).Domaine
            if ($rubrique) { return [string]$rubrique.Nom }
        } catch { }   # illisible : champ vide
    }
    return ''
}

function Format-Compte($Compte) { '{0}\{1}' -f $Compte.Domaine, $Compte.Compte }

# Ce compte a-t-il pu servir ? Les etapes de la phase 1 n'ont pas encore besoin du domaine.
function Test-CompteUtilise { [bool](Get-CompteDomaine).Compte -and $script:Etat.Sessions.Contains('2') }

# Vrai si $Nouveau remplace un compte qui a deja pu servir
function Test-AutreCompte($Ancien, $Nouveau) {
    return ([bool]$Ancien.Compte -and $script:Etat.Sessions.Contains('2') -and (Format-Compte $Ancien) -ne (Format-Compte $Nouveau))
}

function Save-Identifiants($Table) {
    Protect-DossierSecrets (Get-DossierSecrets)   # les droits d'abord, le fichier ensuite
    $json = [ordered]@{}
    $connus = Import-Identifiants
    $actuel = $null
    if ($connus.Count -gt 0) { $actuel = Read-Json (Get-CheminSecrets) }
    foreach ($nom in $NomsIdentifiants) {
        if (-not $Table.ContainsKey($nom)) { continue }
        # Mot de passe inchange : garder son texte chiffre, une etape s'en sert pour savoir s'il a deja ete valide
        if ($connus.ContainsKey($nom) -and $connus[$nom].MotDePasse -ceq $Table[$nom].MotDePasse) { $secret = [string]$actuel.$nom.Secret }
        else { $secret = Protect-Secret $Table[$nom].MotDePasse }
        $json[$nom] = [ordered]@{ Domaine = $Table[$nom].Domaine; Compte = $Table[$nom].Compte; Secret = $secret }
    }
    Write-TextFile (Get-CheminSecrets) ($json | ConvertTo-Json)
    # Le nom du compte survit a l'abandon, pour redemander son mot de passe
    if ($Table.ContainsKey('Domaine')) {
        $ancien = Get-CompteDomaine
        $script:Etat.CompteDomaine = [ordered]@{ Domaine = $Table.Domaine.Domaine; Compte = $Table.Domaine.Compte }
        Save-Etat
        if (Test-AutreCompte $ancien $Table.Domaine) { Write-Journal 'ATTENTION' (T 'log_autre_compte' (Format-Compte $ancien), (Format-Compte $Table.Domaine), $script:Session.Nom) }
    }
}

# Leve une erreur si le fichier ne peut pas etre efface
function Clear-Identifiants {
    $script:Secrets = @()
    if (-not (Test-Path -LiteralPath (Get-CheminSecrets))) { return }
    Remove-Item -LiteralPath (Get-CheminSecrets) -Force -ErrorAction Stop
    Write-Journal 'INFO' (T 'log_id_effaces')
}

function Hide-Secrets([string]$Texte) {
    foreach ($secret in $script:Secrets) { if ($secret.Length -ge 4) { $Texte = $Texte.Replace($secret, '********') } }
    return $Texte
}

# Controle de la saisie. Retourne la cle du message d'erreur, ou '' si tout est bon.
# Un mot de passe laisse vide garde celui deja enregistre.
function Test-Saisie($Saisie, $Existants) {
    if ($Saisie.ContainsKey('AdminLocal')) {
        $local = $Saisie.AdminLocal
        if ($local.MotDePasse -cne $local.Confirmation) { return 'id_differents' }
        if (-not $local.MotDePasse -and -not $Existants.ContainsKey('AdminLocal')) { return 'id_vide' }
    }
    if ($Saisie.ContainsKey('Domaine')) {
        $domaine = $Saisie.Domaine
        if ($domaine.Domaine -notmatch '^[A-Za-z0-9._-]+$') { return 'id_format_domaine' }
        if ($domaine.Compte -notmatch '^[^\\/@"\[\]:;|=,+*?<>]+$') { return 'id_format_compte' }
        if (-not $domaine.MotDePasse) {
            if (-not $Existants.ContainsKey('Domaine') -or $Existants.Domaine.Compte -ne $domaine.Compte -or $Existants.Domaine.Domaine -ne $domaine.Domaine) { return 'id_vide' }
        }
    }
    return ''
}

# Champ masque avec sa propre case "Voir", decochee a l'ouverture. Retourne le champ.
function New-ChampMotDePasse($Zone, [int]$Y) {
    $champ = New-TextBox $Zone '' 170 $Y 190
    $champ.UseSystemPasswordChar = $true
    $voir = New-Check $Zone (T 'id_voir') 370 $Y 78 $false
    $voir.TabStop = $false   # Tab passe directement au champ suivant
    $voir.Tag = $champ
    $voir.Add_CheckedChanged({ $this.Tag.UseSystemPasswordChar = -not $this.Checked })
    return $champ
}

# Demande les identifiants et les enregistre. $true si c'est fait, $false si annule.
function Show-Identifiants([string[]]$Noms, [string]$Motif) {
    Show-FenetrePrincipale
    $etat = @{ Noms = $Noms; Champs = @{}; Existants = (Import-Identifiants); Valide = $false }
    $form = New-BaseForm "$AppName - $(T 'id_titre')" 480 400
    $form.MinimizeBox = $false
    [void](New-Label $form $Motif 16 12 448 40)
    $y = 58
    if ($Noms -contains 'AdminLocal') {
        $zone = New-Zone $form 12 $y 456 104
        [void](New-Label $zone (T 'id_local') 12 8 432)
        [void](New-Label $zone (T 'id_mdp') 12 39 150 -Muted)
        $etat.Champs.Local = New-ChampMotDePasse $zone 36
        [void](New-Label $zone (T 'id_confirmer') 12 71 150 -Muted)
        $etat.Champs.Confirmation = New-ChampMotDePasse $zone 68
        $y += 112
    }
    if ($Noms -contains 'Domaine') {
        $connu = Get-CompteDomaine
        if ($etat.Existants.ContainsKey('Domaine')) { $connu = $etat.Existants.Domaine }
        $domaine = if ($connu.Domaine) { $connu.Domaine } else { Get-DomaineReglages }
        $verrouille = Test-CompteUtilise
        $zone = New-Zone $form 12 $y 456 136
        [void](New-Label $zone (T 'id_domaine') 12 8 432)
        [void](New-Label $zone (T 'id_nom_domaine') 12 39 150 -Muted)
        $etat.Champs.NomDomaine = New-TextBox $zone $domaine 170 36 270
        [void](New-Label $zone (T 'id_compte') 12 71 150 -Muted)
        $etat.Champs.Compte = New-TextBox $zone $connu.Compte 170 68 270
        [void](New-Label $zone (T 'id_mdp') 12 103 150 -Muted)
        $etat.Champs.Domaine = New-ChampMotDePasse $zone 100
        $y += 144
        if ($verrouille) {
            # Compte deja utilise : seul son mot de passe est demande, sauf choix contraire
            $zone.Height = S 168
            $etat.Champs.NomDomaine.ReadOnly = $true
            $etat.Champs.Compte.ReadOnly = $true
            $autre = New-Check $zone (T 'id_autre_compte') 170 134 270 $false
            $autre.ForeColor = $script:Pal.Caution
            $autre.Tag = @{ Champs = $etat.Champs; Connu = $connu }
            $autre.Add_CheckedChanged({
                $lies = $this.Tag
                foreach ($champ in @($lies.Champs.NomDomaine, $lies.Champs.Compte)) { $champ.ReadOnly = -not $this.Checked }
                if (-not $this.Checked) { $lies.Champs.NomDomaine.Text = $lies.Connu.Domaine; $lies.Champs.Compte.Text = $lies.Connu.Compte }
                $lies.Champs.Domaine.Text = ''
                if ($this.Checked) { [void]$lies.Champs.Compte.Focus(); $lies.Champs.Compte.SelectAll() } else { [void]$lies.Champs.Domaine.Focus() }
            })
            $form.ActiveControl = $etat.Champs.Domaine
            $y += 32
        }
    }
    $etat.Erreur = New-Label $form '' 16 $y 448 24
    $etat.Erreur.ForeColor = $script:Pal.Warning
    $y += 30
    $annuler = New-Btn $form (T 'annuler') 238 $y 110 32
    $annuler.DialogResult = 'Cancel'
    $valider = New-Btn $form (T 'enregistrer') 354 $y 110 32 {
        $saisie = @{}
        if ($etat.Noms -contains 'AdminLocal') { $saisie.AdminLocal = @{ MotDePasse = $etat.Champs.Local.Text; Confirmation = $etat.Champs.Confirmation.Text } }
        if ($etat.Noms -contains 'Domaine') { $saisie.Domaine = @{ Domaine = $etat.Champs.NomDomaine.Text.Trim(); Compte = $etat.Champs.Compte.Text.Trim(); MotDePasse = $etat.Champs.Domaine.Text } }
        $probleme = Test-Saisie $saisie $etat.Existants
        if ($probleme) { $etat.Erreur.Text = T $probleme; return }
        $ancien = Get-CompteDomaine
        if ($saisie.ContainsKey('Domaine') -and (Test-AutreCompte $ancien $saisie.Domaine) -and
            (Show-Danger (T 'danger_compte') (T 'autre_compte_risques' (Format-Compte $ancien), (Format-Compte $saisie.Domaine)) @(T 'danger_continuer')) -ne 0) { return }
        $table = $etat.Existants
        if ($saisie.ContainsKey('AdminLocal') -and $saisie.AdminLocal.MotDePasse) { $table.AdminLocal = @{ Domaine = ''; Compte = ''; MotDePasse = $saisie.AdminLocal.MotDePasse } }
        if ($saisie.ContainsKey('Domaine') -and $saisie.Domaine.MotDePasse) { $table.Domaine = $saisie.Domaine }
        try { Save-Identifiants $table; $etat.Valide = $true; $this.FindForm().Close() }
        catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn) }
    } -Primary
    $form.AcceptButton = $valider
    $form.CancelButton = $annuler
    $form.ClientSize = New-Object System.Drawing.Size((S 480), (S ($y + 46)))
    Show-Dialog $form
    $form.Dispose()
    if ($etat.Valide) { Write-Journal 'INFO' (T 'log_id_saisis' $script:Session.Nom) }
    return $etat.Valide
}

# La phase a-t-elle besoin d'identifiants pas encore saisis ?
function Test-IdentifiantsManquants([int]$Phase) {
    if ($Phase -eq 4) { return $false }
    $connus = Import-Identifiants
    return (@(Get-IdentifiantsUtiles $Phase | Where-Object { -not $connus.ContainsKey($_) }).Count -gt 0)
}

# Vrai si tout est enregistre, au besoin apres l'avoir demande. Inutile en phase 4 : ils sont deja effaces.
function Confirm-Identifiants([int]$Phase) {
    if ($Phase -eq 4) { return $true }
    $connus = Import-Identifiants
    $manquants = @(Get-IdentifiantsUtiles $Phase | Where-Object { -not $connus.ContainsKey($_) })
    if ($manquants.Count -eq 0) { return $true }
    return (Show-Identifiants $manquants (T 'id_motif'))
}

# Un script a signale un identifiant refuse : nouvelle saisie, une seule fois. L'etape attend ensuite un clic.
# Pas d'essais en boucle : ils verrouilleraient le compte du domaine.
function Resolve-Refus {
    $nom = T 'id_local'
    if ($script:NomRefuse -eq 'Domaine') { $nom = T 'id_domaine' }
    [void](Show-Identifiants @($script:NomRefuse) (T 'id_refuse' $nom))
    Update-Affichage
}

# ---------------------------------------------------------------- Raccourci du Bureau public et tache planifiee
function Get-CheminRaccourci { Join-Path ([Environment]::GetFolderPath('CommonDesktopDirectory')) "$AppName.lnk" }

# Faux si un raccourci deja present (cree avant la 1.4.6) n'utilise pas l'icone du programme
function Test-IconeRaccourci([string]$Chemin) {
    if (-not (Test-Path -LiteralPath $script:IconPath)) { return $true }
    $shell = New-Object -ComObject WScript.Shell
    try { return $shell.CreateShortcut($Chemin).IconLocation -eq "$($script:IconPath),0" }
    finally { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell) }
}

# Demande a Windows de relire l'icone d'un raccourci, sinon il peut garder l'ancienne a l'ecran
function Update-IconeBureau([string]$Chemin) {
    try {
        $api = Add-Type -Name Bureau -Namespace Ipc -PassThru -MemberDefinition @'
[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern void SHChangeNotify(int evenement, uint type, string chemin, IntPtr second);
'@
        $api::SHChangeNotify(0x2000, 0x3005, $Chemin, [IntPtr]::Zero)   # element modifie, chemin en texte, sans attendre
    } catch { }   # seulement l'affichage
}

# Raccourcis des deux programmes, crees au premier lancement et remis s'ils manquent :
#   dossier du programme          : InstallationPC et "Configurer mon poste"
#   menu Demarrer de tout le PC   : "Configurer mon poste" (celui d'InstallationPC est gere par Update-Integration)
function Update-Raccourcis {
    if (-not (Test-Path -LiteralPath $script:IconPath)) { Save-IconFile }   # avant les raccourcis, sinon ils perdent leur icone
    $programme = Get-DossierProgramme
    $icone = Join-Path $script:DataDir 'icones\utilisateur.ico'
    if (-not (Test-Path -LiteralPath $icone)) { $icone = $script:IconPath }
    $liens = @(
        @{ Chemin = Join-Path $programme "$AppName.lnk"; Icone = $script:IconPath; Options = '' }
        @{ Chemin = Join-Path $programme $NomLienUtilisateur; Icone = $icone; Options = ' -Utilisateur' }
        @{ Chemin = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) $NomLienUtilisateur; Icone = $icone; Options = ' -Utilisateur' }
    )
    $shell = New-Object -ComObject WScript.Shell
    try {
        foreach ($lien in $liens) {
            if ((Test-Path -LiteralPath $lien.Chemin) -and $shell.CreateShortcut($lien.Chemin).IconLocation -eq "$($lien.Icone),0") { continue }
            Set-Shortcut $lien.Chemin $SelfPath
            $raccourci = $shell.CreateShortcut($lien.Chemin)
            $raccourci.Arguments = "$($raccourci.Arguments)$($lien.Options)".Trim()
            $raccourci.IconLocation = "$($lien.Icone),0"
            $raccourci.Save()
            Update-IconeBureau $lien.Chemin
        }
    } finally { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell) }
}

# Raccourci et tache planifiee : presents tant que le process n'est pas fini, retires ensuite
function Update-AccesPoste {
    if ($IsIse -or $script:ErreurEtat -or -not $script:Session.Eleve) { return }
    Initialize-DossierTaches
    $raccourci = Get-CheminRaccourci
    $raccourciPresent = Test-Path -LiteralPath $raccourci
    $tachePresente = Test-Path -LiteralPath (Join-Path $env:SystemRoot "System32\Tasks$DossierTaches\$NomTache")
    if ($script:Etat.Termine -or $script:Etat.Abandonne) {
        if ($raccourciPresent) { Remove-Item -LiteralPath $raccourci -Force -ErrorAction Stop }
        if ($tachePresente) {
            $sortie = & "$env:SystemRoot\System32\schtasks.exe" /Delete /TN "$DossierTaches\$NomTache" /F 2>&1
            if ($LASTEXITCODE -ne 0) { throw "schtasks : $sortie" }
        }
        if ($raccourciPresent -or $tachePresente) { Write-Journal 'INFO' (T 'log_acces_retire') }
        return
    }
    # Au premier lancement, la template n'ecrit le fichier de l'icone que plus tard : le raccourci l'aurait perdue
    if (-not (Test-Path -LiteralPath $script:IconPath)) { Save-IconFile }
    if (-not $raccourciPresent -or -not (Test-IconeRaccourci $raccourci)) {
        Set-Shortcut $raccourci $SelfPath
        Update-IconeBureau $raccourci
    }
    if (-not $tachePresente -or $script:Etat.Tache -ne $SelfPath) {
        Register-Tache
        $script:Etat.Tache = $SelfPath
        Save-Etat
    }
}

# ---------------------------------------------------------------- Moteur d'execution
# Un seul moteur a la fois sur le poste, meme si deux sessions sont ouvertes
function Lock-Machine {
    try {
        $script:MutexMachine = New-Object System.Threading.Mutex($false, $VerrouMoteur)
        try { $libre = $script:MutexMachine.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $libre = $true }
    } catch { $libre = $false }
    if (-not $libre) {
        if ($script:MutexMachine) { $script:MutexMachine.Dispose() }
        $script:MutexMachine = $null
    }
    return $libre
}

function Unlock-Machine {
    if (-not $script:MutexMachine) { return }
    try { $script:MutexMachine.ReleaseMutex() } catch { }
    $script:MutexMachine.Dispose()
    $script:MutexMachine = $null
}

# Phases 3 et 4 : la session qui a commence, si ce n'est pas la session actuelle. $null sinon.
function Get-AutreSession([int]$Phase) {
    if ($Phase -lt 3 -or ($Phase -eq 4 -and (Test-PhaseSautee 4))) { return $null }   # le controle final marche dans toute session
    foreach ($cle in @("$Phase", '3')) {
        if ($script:Etat.Sessions.Contains($cle)) {
            $session = $script:Etat.Sessions[$cle]
            if ($session.Sid -ne $script:Session.Sid) { return $session }
            return $null
        }
    }
    return $null
}

# Quelque chose a-t-il deja ete fait ou commence ?
function Test-Avancement {
    if ([int]$script:Etat.Phase -gt 1) { return $true }
    foreach ($fiche in $script:Etat.Etapes.Values) { if ($fiche.Statut -ne 'attente') { return $true } }
    return $false
}

# Question avec une action conseillee, une action risquee et Annuler. Retourne 0, 1 ou 2.
function Show-ChoixTriple([string]$Titre, [string]$Texte, [string]$Conseille, [string]$Risque) {
    Show-FenetrePrincipale
    $form = New-BaseForm "$AppName - $Titre" 560 200
    $form.MinimizeBox = $false
    $form.TopMost = $true
    $corps = New-Label $form $Texte 16 16 528 120
    $corps.AutoEllipsis = $false
    $annuler = New-Btn $form (T 'annuler') 16 152 110 32
    $annuler.DialogResult = 'Cancel'
    $second = New-Btn $form $Risque 194 152 170 32
    $second.DialogResult = 'No'
    $second.ForeColor = $script:Pal.Warning
    $premier = New-Btn $form $Conseille 374 152 170 32 -Primary
    $premier.DialogResult = 'Yes'
    $form.AcceptButton = $premier
    $form.CancelButton = $annuler
    $form.ActiveControl = $premier
    Show-Dialog $form
    $reponse = switch ([string]$form.DialogResult) { 'Yes' { 0 } 'No' { 1 } default { 2 } }
    $form.Dispose()
    return $reponse
}

# Apres un abandon. Retourne 'reprendre', 'zero' ou 'annuler'.
function Show-RepriseAbandon {
    $phase = [int]$script:Etat.Phase
    $etape = Get-EtapeSuivante $phase
    if ($etape) { $texte = T 'reprise_abandon_etape' $phase, $etape.Titre, (T "statut_$((Get-Fiche $phase $etape.Id).Statut)") }
    else { $texte = T 'reprise_abandon_phase' $phase }
    $choix = Show-ChoixTriple (T 'reprise_abandon_titre') ($texte + "`r`n`r`n" + (T 'reprise_abandon_aide')) (T 'reprendre') (T 'repartir_zero')
    return @('reprendre', 'zero', 'annuler')[$choix]
}

# Lance ou reprend la phase en cours. -Auto : reprise a l'ouverture de session, sans question.
function Start-Execution([switch]$Auto) {
    if ($script:Execution) { return }
    Import-Etat   # une autre session a pu avancer
    $phase = [int]$script:Etat.Phase
    if ($script:ErreurEtat) { Update-Affichage; [void](Show-Msg $script:ErreurEtat -Warn); return }
    if (Test-RedemarrageRequis) { Show-Redemarrage (T 'redemarrage_attente'); return }
    if (-not $script:Session.Eleve) { Update-Affichage; [void](Show-Msg (T 'droits_requis') -Warn); return }
    if ($script:Etat.Abandonne -and (Test-Avancement)) {
        $choix = Show-RepriseAbandon
        if ($choix -eq 'annuler') { Update-Affichage; return }
        try {
            if ($choix -eq 'zero') {
                Clear-Progression $true   # Abandonne reste vrai tant que rien n'a demarre
                Write-Journal 'ATTENTION' (T 'log_effacer')
            } else {
                $etape = Get-EtapeSuivante $phase
                if ($etape) {
                    $fiche = Get-Fiche $phase $etape.Id
                    $fiche.Statut = 'attente'
                    $fiche.Essais = 0
                    $fiche.Refus = 0
                    Save-Etat
                    Write-Journal 'INFO' (T 'log_reprise_abandon' $phase, $etape.Titre) $etape.Id
                }
            }
        } catch { Update-Affichage; [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn); return }
        $phase = [int]$script:Etat.Phase
        $script:PhaseVue = $phase
    }
    if (@(Get-Etapes $phase).Count -eq 0) { Update-Affichage; [void](Show-Msg (T 'aucune_etape' $phase) -Warn); return }
    if (-not (Test-SessionPhase $phase $script:Session)) {
        Update-Affichage
        if ($Auto) { return }
        if ((Show-Danger (T 'danger_session') (T 'session_confirmer' $phase, (Get-TitreSession $phase), $script:Session.Nom) @(T 'danger_continuer')) -ne 0) { return }
        Write-Journal 'ATTENTION' (T 'log_session_forcee' $phase, $script:Session.Nom)
    } elseif ($precedente = Get-AutreSession $phase) {
        Update-Affichage
        if ((Show-Danger (T 'danger_compte') (T 'autre_session_risques' $precedente.Nom, $script:Session.Nom) @(T 'danger_continuer')) -ne 0) { return }
        Write-Journal 'ATTENTION' (T 'log_autre_compte' $precedente.Nom, $script:Session.Nom, $script:Session.Nom)
        foreach ($cle in @('3', '4')) {   # accepte une fois pour toutes
            if ($script:Etat.Sessions.Contains($cle)) { $script:Etat.Sessions[$cle].Sid = $script:Session.Sid; $script:Etat.Sessions[$cle].Nom = $script:Session.Nom }
        }
    }
    if ((Get-EtapeSuivante $phase) -and (Test-IdentifiantsManquants $phase)) {
        if (-not (Confirm-Identifiants $phase)) { Update-Affichage; [void](Show-Msg (T 'id_requis') -Warn); return }
        # Rien ne demarre juste apres la saisie : attendre un clic. L'accord de reprise apres abandon est garde.
        try {
            $script:Etat.Abandonne = $false
            Save-Etat
            Update-AccesPoste
        } catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn) }
        Update-Affichage
        return
    }
    if (-not (Lock-Machine)) { [void](Show-Msg (T 'deja_en_cours') -Warn); return }

    try {
        if (-not $script:Etat.Sessions.Contains("$phase")) {
            $script:Etat.Sessions["$phase"] = [ordered]@{ Sid = $script:Session.Sid; Nom = $script:Session.Nom; Debut = Get-Horodatage; Fin = '' }
        }
        $script:Etat.Suspendue = $false
        $script:Etat.Abandonne = $false
        Save-Etat
        Update-AccesPoste   # remis en place si la preparation avait ete abandonnee
    } catch {
        Unlock-Machine
        [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn)
        return
    }

    Start-Moteur $phase $null
}

# Execute une seule etape choisie a la main, quel que soit l'ordre, son statut ou la session.
# -Relance : bouton Relancer, sans la mention "forcee".
function Start-EtapeForcee([int]$Phase, [string]$Id, [switch]$Relance) {
    if ($script:Execution) { return }
    Import-Etat
    if ($script:ErreurEtat) { Update-Affichage; [void](Show-Msg $script:ErreurEtat -Warn); return }
    if (-not $script:Session.Eleve) { [void](Show-Msg (T 'droits_requis') -Warn); return }
    $etape = @(Get-Etapes $Phase) | Where-Object { $_.Id -eq $Id } | Select-Object -First 1
    if (-not $etape) { Update-Affichage; return }
    if (Test-IdentifiantsManquants $Phase) {
        if (-not (Confirm-Identifiants $Phase)) { [void](Show-Msg (T 'id_requis') -Warn) }
        Update-Affichage   # comme pour la phase : refaire le clic apres la saisie
        return
    }
    if (-not (Lock-Machine)) { [void](Show-Msg (T 'deja_en_cours') -Warn); return }
    try {
        $fiche = Get-Fiche $Phase $Id
        if ($StatutsFinis -contains $fiche.Statut) { Clear-Reponse $Phase $Id }   # deja faite : reposer ses questions
        $fiche.Essais = 0
        $fiche.Forcee = [int](-not $Relance)
        $fiche.Refus = 0
        $script:Etat.Suspendue = $true
        Save-Etat
    } catch {
        Unlock-Machine
        [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn)
        return
    }
    $script:PhaseVue = $Phase
    Start-Moteur $Phase $etape -Relance:$Relance
}

# Partie commune : $Cible = etape forcee, ou $null pour derouler la phase
function Start-Moteur([int]$Phase, $Cible, [switch]$Relance) {
    $script:AbandonDemande = $false
    # Phase : celle de l'etape en cours. PhaseBase : celle a derouler. File : etapes a relancer avant la suite.
    $script:Execution = @{ PhaseBase = $Phase; File = (New-Object System.Collections.ArrayList); Relance = [bool]$Relance; Phase = $Phase; Etape = $null; Proc = $null; Journal = $null; Pause = $false; Arret = ''; Cible = $Cible; Lancee = $false; RedemarrageDu = $false; Questions = (New-Object System.Collections.ArrayList); EnQuestion = $false }
    # Phases sautees : leurs etapes marquees "Phase sautee : executer" passent quand meme, avant la suite.
    # Elles defont ce qu'une phase precedente a laisse : inutiles si aucune n'a ete faite.
    if (-not $Cible) {
        foreach ($sautee in @(1..4 | Where-Object { $_ -lt $Phase -and (Test-PhaseSautee $_) })) {
            if (@($script:Etat.Sessions.Keys | Where-Object { [int]$_ -lt $sautee }).Count -eq 0) { continue }
            foreach ($etape in @(Get-Etapes $sautee | Where-Object { $_.Toujours })) {
                if ($StatutsFinis -notcontains (Get-Fiche $sautee $etape.Id).Statut) { [void]$script:Execution.File.Add(@{ Phase = $sautee; Id = $etape.Id; Obligatoire = $true }) }
            }
        }
    }
    # Une etape lancee seule pose ses questions elle-meme
    if (-not $Cible) { foreach ($etape in @(Get-EtapesAInterroger $Phase)) { [void]$script:Execution.Questions.Add($etape) } }
    $script:Secrets = @((Import-Identifiants).Values | ForEach-Object { $_.MotDePasse })
    if ($Relance) { Write-Journal 'INFO' (T 'log_relance' $Cible.Titre, $Phase, $script:Session.Nom) $Cible.Id }
    elseif ($Cible) { Write-Journal 'ATTENTION' (T 'log_force_execution' $Cible.Titre, $Phase, $script:Session.Nom) $Cible.Id }
    else { Write-Journal 'INFO' (T 'log_phase_debut' $Phase, $script:Session.Nom, $Version) }
    try { Start-EtapeSuivante } catch { Stop-SurErreur $_.Exception.Message; return }
    # Pas d'appel a Invoke-AfterStart : la fenetre de suivi reste visible pendant les etapes
}

# Relance apres un blocage ou un refus : la meme etape seule si elle etait forcee, sinon la phase
function Restart-ApresArret($Cible) {
    if ($Cible) { Start-EtapeForcee $Cible.Phase $Cible.Id -Relance:$Cible.Relance } else { Start-Execution }
}

# Rend la main : plus rien ne tourne
function Stop-Execution {
    if ($script:Execution -and $script:Execution.Proc) { $script:Execution.Proc.Dispose() }
    $script:Execution = $null
    $script:Secrets = @()
    # Identifiants ressaisis pour forcer une ancienne etape : ne pas les garder
    if ([int]$script:Etat.Phase -eq 4 -or $script:Etat.Abandonne) {
        try { Clear-Identifiants } catch { Write-Journal 'ERREUR' (T 'id_non_effaces' $_.Exception.Message) }
    }
    Unlock-Machine
    Update-Affichage
}

# Erreur du moteur lui-meme (disque plein, fichier verrouille...) : tout arreter et le dire
function Stop-SurErreur([string]$Message) {
    $script:MessageErreur = $Message
    $script:AbandonDemande = $false
    Write-Journal 'ERREUR' (T 'moteur_echec' $Message)
    Stop-ProcessusEtape 'stop'
    Stop-Execution
    Start-Delayed 50 { Show-FenetrePrincipale; [void](Show-Msg (T 'moteur_echec' $script:MessageErreur) -Warn) }
}

function Start-EtapeSuivante {
    $run = $script:Execution
    $run.Etape = $null
    $run.Journal = $null
    $run.Phase = $run.PhaseBase
    if ($run.Pause) {
        Write-Journal 'INFO' (T 'log_pause')
        Stop-Execution
        return
    }
    # Toutes les questions d'abord, le travail ensuite
    while ($run.Questions.Count -gt 0) {
        $etape = $run.Questions[0]
        $run.Questions.RemoveAt(0)
        if (Test-Exclue $run.Phase $etape) { continue }
        Start-Question $etape
        return
    }
    $etape = $null
    while (-not $etape -and $run.File.Count -gt 0) {
        $demande = $run.File[0]
        $run.File.RemoveAt(0)
        $etape = @(Get-Etapes $demande.Phase) | Where-Object { $_.Id -eq $demande.Id } | Select-Object -First 1
        if ($etape) { $run.Phase = $demande.Phase }
    }
    if ($etape -and $demande.Obligatoire) { Write-Journal 'INFO' (T 'log_obligatoire' $etape.Titre, $run.Phase) $etape.Id }
    elseif ($etape) { Write-Journal 'INFO' (T 'log_relance' $etape.Titre, $run.Phase, $script:Session.Nom) $etape.Id }
    elseif ($run.Cible) {
        if ($run.Lancee) { Stop-Execution; return }   # une seule etape
        $run.Lancee = $true
        $etape = $run.Cible
    } else {
        $etape = Get-EtapeSuivante $run.Phase
        if (-not $etape) {
            if (@(Get-EtapesDecochees $run.Phase).Count -eq 0) { Complete-Phase; return }
            # Des etapes decochees restent a faire : ne pas clore la phase sans accord
            Update-Affichage
            Start-Delayed 50 { Resolve-Decochees }
            return
        }
    }

    $fiche = Get-Fiche $run.Phase $etape.Id
    if ($fiche.Statut -eq 'encours') { Write-Journal 'ATTENTION' (T 'log_coupure' $etape.Titre) $etape.Id }
    $run.Etape = $etape

    # Garde-fou contre les boucles de redemarrage
    if ([int]$fiche.Essais -ge $etape.Essais) {
        Complete-Etape @{ Statut = 'erreur'; Redemarrer = $false; Bloquant = $true; Message = (T 'msg_essais' $fiche.Essais) } $null
        return
    }

    Initialize-Suivi $etape ''
    $fiche.Statut = 'encours'
    if (-not $run.Cible) { $fiche.Forcee = 0 }
    $fiche.Essais = [int]$fiche.Essais + 1
    $fiche.Debut = Get-Horodatage
    $fiche.Fin = ''
    $fiche.Duree = 0
    $fiche.Code = $null
    $fiche.Message = ''
    $fiche.Compte = $script:Session.Nom
    $fiche.Journal = $run.Journal
    Save-Etat   # avant le lancement : une coupure sera detectee
    Write-Journal 'INFO' (T 'log_etape_debut' $etape.Titre, $fiche.Essais) $etape.Id

    Start-ProcessusEtape $etape 'travail' $fiche.Essais
    Update-Affichage
}

# Prepare le journal et le suivi du prochain processus
function Initialize-Suivi($Etape, [string]$Suffixe) {
    $run = $script:Execution
    $horodatage = (Get-Date).ToString('yyyyMMdd-HHmmss')
    $dossier = Join-Path (Get-DossierJournaux) "phase$($run.Phase)"
    [void][System.IO.Directory]::CreateDirectory($dossier)
    $run.Journal = Join-Path $dossier "$($Etape.Id)$($Suffixe)_$horodatage.log"
    $run.Alertes = 0
    $run.Message = ''
    $run.DerniereErreur = ''
    $run.Progres = -1
    $run.Arret = ''
    $run.Refus = ''
    $run.FinVue = $null
}

# Lance le script d'une etape. $Mode : 'questions' (demander et garder les reponses) ou 'travail'.
function Start-ProcessusEtape($Etape, [string]$Mode, [int]$Essai) {
    $run = $script:Execution
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $PowerShellExe
    $info.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $Etape.Chemin
    $info.WorkingDirectory = Split-Path -Parent $Etape.Chemin
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardInput = $true    # un Read-Host oublie ne bloque pas
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = $Utf8
    $info.StandardErrorEncoding = $Utf8
    $premier = ''
    if ($script:Etat.Sessions.Contains('1')) { $premier = [string]$script:Etat.Sessions['1'].Sid }
    $delaiAuto = 0
    if ($script:Cfg.ModeAuto) { $delaiAuto = [math]::Max(5, [int]$script:Cfg.DelaiAuto) }
    $variables = @{
        IPC_RACINE   = Split-Path -Parent $SelfPath
        IPC_DONNEES  = $script:DataDir
        IPC_PHASE    = $run.Phase
        IPC_ETAPE    = $Etape.Id
        IPC_ESSAI    = $Essai
        IPC_SID_TEMP = $premier
        IPC_MODE     = $Mode
        IPC_AUTO     = $delaiAuto
        IPC_ECRAN_VERROUILLAGE = $script:Cfg.EcranVerrouillage   # lu par phase3\045-ecran-verrouillage.ps1
        IPC_SONNERIE = 1            # ce programme comprend la ligne [SONNERIE]
        IPC_RESSOURCES = Join-Path (Get-DossierProgramme) $DataFolderName   # images, logiciels... ; en mode utilisateur, IPC_DONNEES est dans son profil
    }
    foreach ($nom in $variables.Keys) { $info.EnvironmentVariables[$nom] = [string]$variables[$nom] }
    $run.Attend = $false
    $run.Chrono = [System.Diagnostics.Stopwatch]::StartNew()
    $run.Proc = [System.Diagnostics.Process]::Start($info)
    $run.Proc.StandardInput.Close()
    # Lectures asynchrones relevees par le minuteur : l'interface n'attend jamais
    $run.Flux = @(
        @{ Lecteur = $run.Proc.StandardOutput; Tache = $run.Proc.StandardOutput.ReadLineAsync(); Erreur = $false; Fini = $false }
        @{ Lecteur = $run.Proc.StandardError; Tache = $run.Proc.StandardError.ReadLineAsync(); Erreur = $true; Fini = $false }
    )
}

# Lance une etape seulement pour ses questions. Son statut et ses essais ne changent pas.
# Le script rend la main tout de suite si ses reponses sont deja enregistrees.
function Start-Question($Etape) {
    $run = $script:Execution
    $run.Etape = $Etape
    $run.EnQuestion = $true
    Initialize-Suivi $Etape '_questions'
    Write-Journal 'DEBUG' (T 'log_question' $Etape.Titre) $Etape.Id
    Start-ProcessusEtape $Etape 'questions' 1
    Update-Affichage
}

# Fin des questions d'une etape. Sans reponse, rien ne demarre : les reponses deja donnees sont gardees.
function Complete-Question([int]$Code) {
    $run = $script:Execution
    $run.EnQuestion = $false
    if ($script:AbandonDemande) {
        Stop-Execution
        Start-Delayed 50 { Complete-Abandon }
        return
    }
    if (-not $run.Arret -and $Code -eq 0) { Start-EtapeSuivante; return }
    $script:Etat.Suspendue = $true   # pas de reprise automatique
    Save-Etat
    if ($run.Arret) { Stop-Execution; return }
    if ($Code -eq $CodeRefus -and $run.Refus) {
        $script:NomRefuse = $run.Refus
        Stop-Execution
        Start-Delayed 50 { Resolve-Refus }
        return
    }
    $script:MessageQuestion = T 'question_sans_reponse' $run.Etape.Titre
    if ($Code -ne $CodeSansReponse) {
        $detail = $run.DerniereErreur
        if (-not $detail) { $detail = T 'msg_code' $Code }
        $script:MessageQuestion = T 'question_echec' $run.Etape.Titre, $detail
    }
    Write-Journal 'ATTENTION' $script:MessageQuestion $run.Etape.Id
    Stop-Execution
    Start-Delayed 50 { Show-FenetrePrincipale; [void](Show-Msg $script:MessageQuestion -Warn) }
}

# Une ligne ecrite par le script. Prefixes : [DEBUG] [INFO] [OK] [ATTENTION] [ERREUR] [PROGRES] [REFUS]
function Read-LigneEtape([string]$Ligne, [bool]$FluxErreur) {
    $run = $script:Execution
    if (-not $Ligne.Trim()) { return }
    $Ligne = Hide-Secrets $Ligne
    $niveau = 'INFO'
    $texte = $Ligne
    if ($FluxErreur) {
        $niveau = 'ATTENTION'
        if (-not $run.DerniereErreur) { $run.DerniereErreur = $Ligne.Trim() }
    } elseif ($Ligne -cmatch '^\[(DEBUG|INFO|OK|ATTENTION|ERREUR|PROGRES|REFUS|SONNERIE)\]\s?(.*)$') {
        $niveau = $Matches[1]
        $texte = $Matches[2]
    } elseif ($Ligne -match '^(WARNING|AVERTISSEMENT)\s*:\s*(.*)$') {
        $niveau = 'ATTENTION'
        $texte = $Matches[2]
    }
    if ($niveau -eq 'SONNERIE') { Set-AttenteEtape ($texte.Trim() -eq 'debut'); return }
    if ($niveau -eq 'REFUS') {
        if ($NomsIdentifiants -contains $texte.Trim()) { $run.Refus = $texte.Trim() }
        return
    }
    if ($niveau -eq 'PROGRES') {
        if ($texte -match '^(\d{1,3})\b\s*(.*)$') {
            $run.Progres = [math]::Min(100, [int]$Matches[1])
            if ($Matches[2]) { Write-Journal 'DEBUG' "$($run.Progres)% $($Matches[2])" $run.Etape.Id }
        }
        return
    }
    if ($niveau -eq 'ATTENTION') { $run.Alertes++; if (-not $FluxErreur) { $run.Message = $texte } }
    if ($niveau -eq 'ERREUR') { $run.Alertes++; $run.DerniereErreur = $texte }
    Write-Journal $niveau $texte $run.Etape.Id
}

# Tue le script et tous les programmes qu'il a lances
function Stop-ProcessusEtape([string]$Motif) {
    $run = $script:Execution
    if (-not $run -or -not $run.Proc -or $run.Arret) { return }
    $run.Arret = $Motif
    try {
        if (-not $run.Proc.HasExited) {
            Start-Process -FilePath "$env:SystemRoot\System32\taskkill.exe" -ArgumentList "/PID $($run.Proc.Id) /T /F" -WindowStyle Hidden
        }
    } catch { Write-Journal 'ERREUR' $_.Exception.Message $run.Etape.Id }
}

# Appele par le minuteur : lit les sorties, surveille le delai, detecte la fin
function Update-Execution {
    $run = $script:Execution
    if (-not $run -or -not $run.Proc) { return }
    foreach ($flux in $run.Flux) {
        for ($i = 0; $i -lt 100 -and -not $flux.Fini -and $flux.Tache.IsCompleted; $i++) {
            $ligne = $null
            try { $ligne = $flux.Tache.GetAwaiter().GetResult() } catch { }
            if ($null -eq $ligne) { $flux.Fini = $true; break }
            $flux.Tache = $flux.Lecteur.ReadLineAsync()
            Read-LigneEtape $ligne $flux.Erreur
        }
    }
    if (-not $run.Proc.HasExited) {
        if (-not $run.Arret -and -not $run.EnQuestion -and $run.Etape.Delai -gt 0 -and $run.Chrono.Elapsed.TotalMinutes -ge $run.Etape.Delai) {
            Write-Journal 'ERREUR' (T 'msg_delai') $run.Etape.Id
            Stop-ProcessusEtape 'delai'
        }
        Update-Progression
        return
    }
    if ($run.Attend) { Set-AttenteEtape $false }   # etape coupee fenetre ouverte
    # Un programme laisse en arriere-plan peut garder la sortie ouverte : on n'attend que 3 s
    if (-not $run.FinVue) { $run.FinVue = [System.Diagnostics.Stopwatch]::StartNew() }
    if (@($run.Flux | Where-Object { -not $_.Fini }).Count -gt 0 -and $run.FinVue.Elapsed.TotalSeconds -lt 3) { return }

    $code = $run.Proc.ExitCode
    $message = $run.Message
    if ($run.DerniereErreur) { $message = $run.DerniereErreur }
    $run.Proc.Dispose()
    $run.Proc = $null
    if ($run.EnQuestion) { Complete-Question $code; return }
    Complete-Etape (Resolve-Resultat $code $run.Alertes $message $run.Arret $run.Etape.Continuer) $code
}

# Enregistre le resultat, puis enchaine, s'arrete ou redemarre
function Complete-Etape($Resultat, $Code) {
    $run = $script:Execution
    $etape = $run.Etape
    $phase = $run.Phase
    $fiche = Get-Fiche $phase $etape.Id
    $fiche.Statut = $Resultat.Statut
    $fiche.Message = $Resultat.Message
    $fiche.Code = $Code
    $fiche.Fin = Get-Horodatage
    if ($run.Chrono) { $fiche.Duree = [int]$run.Chrono.Elapsed.TotalSeconds }
    # Relancee apres un avertissement alors qu'un redemarrage etait deja demande : il reste du
    if ($run.RedemarrageDu -and $StatutsFinis -contains $Resultat.Statut) { $Resultat.Redemarrer = $true }
    $run.RedemarrageDu = $false
    $rouvrir = $script:Etat.Termine -and $phase -eq 4 -and $StatutsFinis -notcontains $Resultat.Statut
    if ($rouvrir) { $script:Etat.Termine = $false }
    if ($Resultat.Redemarrer) { Set-RedemarrageRequis }   # avant l'etat : jamais d'etape faite sans redemarrage prevu
    Save-Etat

    $niveau = switch ($Resultat.Statut) { 'ok' { 'OK' } 'ignoree' { 'INFO' } 'reprise' { 'INFO' } 'erreur' { 'ERREUR' } default { 'ATTENTION' } }
    Write-Journal $niveau (T 'log_etape_fin' $etape.Titre, (T "statut_$($Resultat.Statut)"), $fiche.Duree, $Code) $etape.Id
    if ($Resultat.Message -and $Resultat.Statut -ne 'ok') { Write-Journal $niveau $Resultat.Message $etape.Id }

    if ($rouvrir) { Update-AccesPoste }

    if ($script:AbandonDemande) {
        Stop-Execution
        Start-Delayed 50 { Complete-Abandon }
        return
    }
    $cible = $null
    if ($run.Cible) { $cible = @{ Phase = $phase; Id = $etape.Id; Relance = $run.Relance } }
    elseif ($phase -ne $run.PhaseBase) { $cible = @{ Phase = $phase; Id = $etape.Id; Relance = $true } }   # relancee depuis une autre phase
    if ($Code -eq $CodeRefus -and $run.Refus -and -not $fiche.Refus) {
        $fiche.Refus = 1
        $fiche.Statut = 'attente'
        Save-Etat
        $script:NomRefuse = $run.Refus
        Stop-Execution
        Start-Delayed 50 { Resolve-Refus }
        return
    }
    if ($Resultat.Bloquant) {
        $script:Blocage = @{ Phase = $phase; Id = $etape.Id; Titre = $etape.Titre; Message = $Resultat.Message; Journal = $run.Journal; Cible = $cible }
        Stop-Execution
        Start-Delayed 50 { Resolve-Blocage }   # hors du minuteur, qui doit rendre la main
        return
    }
    if ($Resultat.Statut -eq 'interrompue') {
        if (-not $run.RelanceDirecte) { Stop-Execution; return }
        # Interrompue expres pour en relancer une : elle sera reprise a son tour
        $run.RelanceDirecte = $false
        $fiche.Essais = 0
        if (@($run.File | Where-Object { $_.Phase -eq $phase -and $_.Id -eq $etape.Id }).Count -eq 0) { [void]$run.File.Add(@{ Phase = $phase; Id = $etape.Id }) }
        Save-Etat
        Start-EtapeSuivante
        return
    }
    if ($Resultat.Statut -eq 'avertissement' -and $script:Cfg.PopupAvertissement) {
        # L'execution reste ouverte et attend le choix ; redemarrage et suite viennent apres
        $script:Avertissement = @{ Resultat = $Resultat; Cible = $cible }
        Update-Affichage
        Start-Delayed 50 { Resolve-Avertissement }
        return
    }
    Complete-Suite $Resultat $cible
}

# Apres une etape finie : redemarrage si demande, sinon etape suivante
function Complete-Suite($Resultat, $Cible) {
    $phase = $script:Execution.PhaseBase
    if ($Resultat.Redemarrer -and $Cible) {
        Stop-Execution
        if ($Resultat.Statut -eq 'reprise') { Start-Delayed 50 { Show-Redemarrage (T 'force_reprise') } }
        else { Start-Delayed 50 { Show-Redemarrage (T 'force_redemarrage') } }
        return
    }
    if ($Resultat.Redemarrer) {
        # Derniere etape : la phase est close avant le redemarrage
        if ($script:Execution.File.Count -eq 0 -and -not (Get-EtapeSuivante $phase) -and @(Get-EtapesDecochees $phase).Count -eq 0) {
            $script:Execution.Phase = $phase
            Complete-Phase
            return
        }
        Stop-Execution   # une relance en attente est deja notee "attente" : elle passera apres le redemarrage
        Start-Delayed 50 { Show-Redemarrage (T 'redemarrage_reprise') }
        return
    }
    Start-EtapeSuivante
}

function Resolve-Avertissement {
    $run = $script:Execution
    if (-not $run) { return }
    if ($script:AbandonDemande) { Stop-Execution; Complete-Abandon; return }
    $resultat = $script:Avertissement.Resultat
    $cible = $script:Avertissement.Cible
    $etape = $run.Etape
    $texte = $resultat.Message
    if ($resultat.Redemarrer) { $texte += "`r`n`r`n" + (T 'avertissement_redemarrage') }
    $reponse = Show-ChoixEtape $etape.Titre $texte $run.Journal -Avertissement
    if ($reponse -eq 'auto') { $reponse = 'continuer'; Write-Journal 'INFO' (T 'log_choix_auto') $etape.Id }
    else { Write-Journal 'INFO' (T 'log_choix' (T "choix_$reponse")) $etape.Id }
    try {
        if ($reponse -eq 'continuer') { Complete-Suite $resultat $cible; return }
        if ($reponse -eq 'relancer') {
            $fiche = Get-Fiche $run.Phase $etape.Id
            $fiche.Statut = 'attente'
            $fiche.Essais = 0
            $run.RedemarrageDu = $resultat.Redemarrer
            $run.File.Insert(0, @{ Phase = $run.Phase; Id = $etape.Id })
            $run.Pause = $false
            Save-Etat
            Start-EtapeSuivante
            return
        }
        # Arreter : l'etape reste faite, avec son avertissement. Rien ne repart sans un clic.
        $script:Etat.Suspendue = $true
        Save-Etat
        Stop-Execution
    } catch { Stop-SurErreur $_.Exception.Message }
}

# Toutes les etapes cochees sont faites, pas les autres : passer a la suite ou rester dans la phase
function Resolve-Decochees {
    $run = $script:Execution
    if (-not $run) { return }
    if ($script:AbandonDemande) { Stop-Execution; Complete-Abandon; return }
    $noms = @(Get-EtapesDecochees $run.Phase | ForEach-Object { $_.Titre }) -join ', '
    Show-FenetrePrincipale
    try {
        if (Show-Msg (T 'decochees_question' $run.Phase, $noms) -YesNo) {
            Write-Journal 'ATTENTION' (T 'log_decochees' $run.Phase, $noms)
            Complete-Phase
            return
        }
        $script:Etat.Suspendue = $true
        Save-Etat
        Stop-Execution
    } catch { Stop-SurErreur $_.Exception.Message }
}

function Resolve-Blocage {
    $blocage = $script:Blocage
    $reponse = Show-ChoixEtape $blocage.Titre $blocage.Message $blocage.Journal
    if ($reponse -eq 'arreter') { return }
    if ($reponse -eq 'relancer') {
        if (Set-StatutEtape $blocage.Phase $blocage.Id 'attente') { Restart-ApresArret $blocage.Cible }
    } elseif ((Set-StatutEtape $blocage.Phase $blocage.Id 'ignoree') -and -not $blocage.Cible) { Start-Execution }
}

# Changement manuel d'une etape (a relancer, ignoree, ou marquee faite)
function Set-StatutEtape([int]$Phase, [string]$Id, [string]$Statut) {
    if ($script:Execution) { return $false }
    try {
        $fiche = Get-Fiche $Phase $Id
        $fiche.Statut = $Statut
        $fiche.Essais = 0
        $fiche.Refus = 0
        $fiche.Message = T 'msg_manuel' $script:Session.Nom
        if ($Statut -eq 'attente' -and $Phase -eq [int]$script:Etat.Phase) { $script:Etat.Termine = $false }
        Save-Etat
        Update-AccesPoste
        Write-Journal 'ATTENTION' (T 'log_manuel' $Id, (T "statut_$Statut")) $Id
        Update-Affichage
        return $true
    } catch {
        [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn)
        return $false
    }
}

# Ce qui rend le forcage risque pour cette etape, en clair
# -Relance : refaire une etape est voulu, seuls les autres risques comptent
function Get-RisquesForcage([int]$Phase, [string]$Id, [switch]$Relance) {
    $courante = [int]$script:Etat.Phase
    $statut = (Get-Fiche $Phase $Id).Statut
    if (-not $Relance) {
        if ($StatutsFinis -contains $statut) { T 'risque_deja_faite' }
        if ($Phase -lt $courante) { T 'risque_phase_passee' $Phase }
    }
    if ($Phase -gt $courante) { T 'risque_phase_avance' $courante }
    $avant = @()
    foreach ($etape in @(Get-Etapes $Phase)) {
        if ($etape.Id -eq $Id -or ($Relance -and $statut -ne 'attente')) { break }
        $fiche = Get-Fiche $Phase $etape.Id
        if (-not (Test-Exclue $Phase $etape) -and $StatutsFinis -notcontains $fiche.Statut) { $avant += $etape.Titre }
    }
    if ($avant.Count -gt 0) { T 'risque_avant' ($avant -join ', ') }
    if (-not (Test-SessionPhase $Phase $script:Session)) { T 'risque_session' (Get-TitreSession $Phase), $script:Session.Nom }
    if (Test-RedemarrageRequis) { T 'risque_redemarrage' }
}

# Bouton Relancer : a tout moment et dans n'importe quelle phase.
# Rien ne tourne : l'etape est lancee seule. Sinon : apres l'etape en cours ou tout de suite, puis la suite reprend.
function Invoke-Relance([int]$Phase, [string]$Id) {
    if (-not $script:Session.Eleve) { [void](Show-Msg (T 'droits_requis') -Warn); return }
    if ($script:ErreurEtat) { [void](Show-Msg $script:ErreurEtat -Warn); return }
    $etape = @(Get-Etapes $Phase) | Where-Object { $_.Id -eq $Id } | Select-Object -First 1
    if (-not $etape) { return }
    $risques = @(Get-RisquesForcage $Phase $Id -Relance)
    if ($risques.Count -gt 0) {
        $texte = (T 'force_etape' $Phase, $etape.Titre) + "`r`n`r`n-  " + ($risques -join "`r`n-  ")
        if ((Show-Danger (T 'relance_titre') $texte @(T 'relancer')) -ne 0) { return }
    }
    if (-not $script:Execution) { Start-EtapeForcee $Phase $Id -Relance; return }

    $run = $script:Execution
    $encours = $run.Etape
    if (-not $encours -or $run.EnQuestion) { return }   # entre deux etapes : refaire le clic
    $meme = $run.Phase -eq $Phase -and $encours.Id -eq $Id
    if ($meme) {
        $choix = 1
    } else {
        $choix = Show-ChoixTriple (T 'relancer') (T 'relance_question' $etape.Titre, $encours.Titre) (T 'relance_apres') (T 'relance_maintenant')
        if ($choix -eq 2) { return }
    }
    if ($choix -eq 1 -and (Show-Danger (T 'relance_coupure') (T 'relance_risques' $encours.Titre, $etape.Titre) @(T 'relance_arreter')) -ne 0) { return }
    if (-not (Confirm-Identifiants $Phase)) { return }
    # Relu apres les fenetres : l'execution a pu se terminer entre-temps
    if ($script:Execution -ne $run) { if (-not $script:Execution) { Start-EtapeForcee $Phase $Id -Relance }; return }
    if ($script:AbandonDemande) { return }
    $script:Secrets = @((Import-Identifiants).Values | ForEach-Object { $_.MotDePasse })
    try {
        $actuelle = $run.Etape -and $run.Proc -and $run.Phase -eq $Phase -and $run.Etape.Id -eq $Id
        if (@($run.File | Where-Object { $_.Phase -eq $Phase -and $_.Id -eq $Id }).Count -eq 0) { [void]$run.File.Add(@{ Phase = $Phase; Id = $Id }) }
        $fiche = Get-Fiche $Phase $Id
        if ($StatutsFinis -contains $fiche.Statut) { Clear-Reponse $Phase $Id }   # deja faite : reposer ses questions
        $fiche.Essais = 0
        $fiche.Refus = 0
        $fiche.Forcee = 0
        if (-not $actuelle) { $fiche.Statut = 'attente' }   # gardee meme si le PC redemarre avant
        Save-Etat
        Write-Journal 'INFO' (T 'log_relance_demandee' $etape.Titre) $Id
        # Ne pas couper une autre etape que celle annoncee
        if ($choix -eq 1 -and $run.Proc -and $run.Etape.Id -eq $encours.Id) {
            $run.RelanceDirecte = $true
            $run.Pause = $false
            Stop-ProcessusEtape 'stop'
        }
        Update-Affichage
    } catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn) }
}

# Bouton Forcer : executer l'etape seule, ou la marquer faite sans l'executer
function Invoke-Forcage([int]$Phase, [string]$Id) {
    if (-not (Test-ModificationPossible)) { return }
    if ($script:ErreurEtat) { [void](Show-Msg $script:ErreurEtat -Warn); return }
    $etape = @(Get-Etapes $Phase) | Where-Object { $_.Id -eq $Id } | Select-Object -First 1
    if (-not $etape) { return }
    $lignes = @((T 'force_etape' $Phase, $etape.Titre), '')
    foreach ($risque in @(Get-RisquesForcage $Phase $Id)) { $lignes += "-  $risque" }
    $lignes += @('', (T 'force_explication'))
    $choix = Show-Danger (T 'force_titre') ($lignes -join "`r`n") @((T 'force_executer'), (T 'force_marquer'))
    if ($choix -eq 0) { Start-EtapeForcee $Phase $Id }
    elseif ($choix -eq 1) { [void](Set-StatutEtape $Phase $Id 'forcee') }
}

# Bouton Abandonner. Une etape en cours est d'abord arretee ; la suite se fait dans Complete-Etape.
function Invoke-Abandon {
    if (-not $script:Session.Eleve) { [void](Show-Msg (T 'droits_requis') -Warn); return }
    $texte = T 'abandon_texte'
    if ($script:Execution) { $texte = (T 'abandon_encours') + "`r`n`r`n" + $texte }
    if ((Show-Danger (T 'abandon_titre') $texte @(T 'abandon_confirmer')) -ne 0) { return }
    if ($script:Execution) {   # relu apres la fenetre : l'etape a pu finir entre-temps
        $script:AbandonDemande = $true
        Stop-ProcessusEtape 'stop'
        return
    }
    Complete-Abandon
}

function Complete-Abandon {
    $script:AbandonDemande = $false
    if (-not (Lock-Machine)) { [void](Show-Msg (T 'deja_en_cours') -Warn); return }   # une autre session travaille
    Write-Journal 'ATTENTION' (T 'log_abandon' $script:Session.Nom)
    $echecs = @()
    try { Clear-Identifiants } catch { $echecs += T 'id_non_effaces' $_.Exception.Message }
    try {
        if ($script:ErreurEtat) { Clear-Progression $true }   # etat illisible : rien a reprendre
        else { $script:Etat.Abandonne = $true; Save-Etat }
    } catch { $echecs += $_.Exception.Message }
    if ($script:Etat.Abandonne) {
        try { Update-AccesPoste } catch { $echecs += T 'acces_echec' $_.Exception.Message }
    }
    Unlock-Machine
    Update-Affichage
    if ($echecs.Count -gt 0) {
        foreach ($echec in $echecs) { Write-Journal 'ERREUR' $echec }
        [void](Show-Msg ((T 'abandon_partiel') + "`r`n`r`n" + ($echecs -join "`r`n")) -Warn)
        return
    }
    [void](Show-Msg (T 'abandon_fini' (Get-DossierJournaux)))
}

# Archive l'avancement et les valeurs partagees sous un nom date, puis repart d'un etat neuf
function Clear-Progression([bool]$Abandon) {
    $chemin = Get-CheminEtat
    $nouveau = New-EtatMachine
    if (-not $script:ErreurEtat) { $nouveau.Securise = $script:Etat.Securise; $nouveau.Tache = $script:Etat.Tache }
    $nouveau.Abandonne = $Abandon
    $suffixe = (Get-Date).ToString('yyyyMMdd-HHmmss')
    foreach ($fichier in @($chemin, "$chemin.bak", (Join-Path $script:DataDir 'valeurs.json'), (Get-DossierReponses))) {
        if (Test-Path -LiteralPath $fichier) { Move-Item -LiteralPath $fichier -Destination "$fichier.$suffixe" -Force -ErrorAction Stop }
    }
    Write-Etat $chemin $nouveau
    Import-Etat
}

function Complete-Phase {
    $phase = $script:Execution.Phase
    $alertes = 0
    foreach ($etape in @(Get-Etapes $phase)) {
        if (@('avertissement', 'ignoree', 'forcee') -contains (Get-Fiche $phase $etape.Id).Statut) { $alertes++ }
    }
    $suivante = Get-PhaseSuivante $phase
    if ($suivante -eq 4) { Clear-Identifiants }   # avant de clore : en cas d'echec, la phase reste ouverte
    $script:Etat.Sessions["$phase"].Fin = Get-Horodatage
    if ($phase -eq 4) { $script:Etat.Termine = $true } else { $script:Etat.Phase = $suivante }
    Save-Etat
    Write-Journal 'OK' (T 'log_phase_fin' $phase, $alertes)
    if ($phase -eq 4) {
        try { Update-AccesPoste } catch { Write-Journal 'ATTENTION' (T 'acces_echec' $_.Exception.Message) }
    }
    $script:PhaseVue = [int]$script:Etat.Phase
    $script:FinPhase = @{ Phase = $phase; Alertes = $alertes }
    Stop-Execution
    Start-Delayed 50 {
        # Phase 4 sautee : le controle final suit tout seul, sauf s'il faut d'abord redemarrer
        if (-not $script:Etat.Termine -and [int]$script:Etat.Phase -eq 4 -and (Test-PhaseSautee 4) -and -not (Test-RedemarrageRequis)) { Start-Execution; return }
        Show-FinPhase
        Reset-Son
    }
}

# Fin de phase : annonce la session suivante, propose de redemarrer ou de fermer la session
function Show-FinPhase {
    $phase = $script:FinPhase.Phase
    $suivante = [int]$script:Etat.Phase
    $texte = T 'phase_finie' $phase, $script:FinPhase.Alertes
    if ($phase -eq 4 -and (Test-PhaseSautee 4)) { $texte = T 'controle_fini' $script:FinPhase.Alertes }
    if ($phase -eq 4) { $texte += ' ' + (T 'consigne_terminee') }
    elseif ($suivante -eq 4 -and (Test-PhaseSautee 4)) { $texte += ' ' + (T 'consigne_controle') }
    else { $texte += ' ' + (T 'phase_suivante' $suivante, (Get-TitreSession $suivante)) }
    if (Test-RedemarrageRequis) { Show-Redemarrage $texte; return }
    Show-FenetrePrincipale
    if ($phase -eq 4) {
        if (-not (Get-CompteRendu)) { [void](Show-Msg $texte) }
        elseif (Show-Msg ($texte + "`r`n`r`n" + (T 'compte_rendu_question')) -YesNo) { Open-CompteRendu }
        return
    }
    # Meme session pour la suite : rien a fermer, mais chaque phase attend un clic
    if (Test-SessionPhase $suivante $script:Session) { [void](Show-Msg ($texte + "`r`n`r`n" + (T 'consigne_prete' $suivante))); return }
    if (Show-Msg ($texte + "`r`n`r`n" + (T 'deconnexion_question')) -YesNo) { Exit-Session }
}

# ---------------------------------------------------------------- Affichage
function Test-Ui { $script:Ui -and $script:Ui.Form -and -not $script:Ui.Form.IsDisposed }

function Get-CouleurNiveau([string]$Niveau) {
    switch ($Niveau) {
        'ERREUR'    { return $script:Pal.Warning }
        'ATTENTION' { return $script:Pal.Caution }
        'OK'        { return $script:Pal.Success }
        'DEBUG'     { return $script:Pal.Muted }
    }
    return $script:Pal.Text
}

function Write-Console($Ligne) {
    $zone = $script:Ui.Console
    $zone.SelectionStart = $zone.TextLength
    $zone.SelectionLength = 0
    $zone.SelectionColor = Get-CouleurNiveau $Ligne.Niveau
    $zone.AppendText($Ligne.Texte + "`n")
}

function Show-Console {
    $script:Ui.Console.Clear()
    foreach ($ligne in $script:LignesConsole) { Write-Console $ligne }
    $script:Ui.Console.ScrollToCaret()
}

function Add-LigneConsole([string]$Niveau, [string]$Texte) {
    $ligne = @{ Niveau = $Niveau; Texte = $Texte }
    $script:LignesConsole.Add($ligne)
    if ($script:LignesConsole.Count -gt 2000) {   # memoire bornee, le fichier garde tout
        $script:LignesConsole.RemoveRange(0, 1000)
        if (Test-Ui) { Show-Console }
        return
    }
    if (Test-Ui) { Write-Console $ligne; $script:Ui.Console.ScrollToCaret() }
}

function Format-Duree([double]$Secondes) { [TimeSpan]::FromSeconds([int]$Secondes).ToString('hh\:mm\:ss') }

# Message principal : [niveau, texte]
function Get-Consigne {
    $phase = [int]$script:Etat.Phase
    if ($script:ErreurEtat) { return @('ERREUR', $script:ErreurEtat) }
    if ($script:Execution) {
        if ($script:AbandonDemande) { return @('ERREUR', (T 'consigne_abandon')) }
        if ($script:Execution.EnQuestion) { return @('ATTENTION', (T 'consigne_questions' $script:Execution.Etape.Titre)) }
        if ($script:Execution.Relance) { return @('INFO', (T 'consigne_relance' $script:Execution.Phase, $script:Execution.Cible.Titre)) }
        if ($script:Execution.Cible) { return @('ERREUR', (T 'consigne_forcee' $script:Execution.Phase, $script:Execution.Cible.Titre)) }
        if (-not $script:Execution.Proc -and $script:Execution.Etape) { return @('ATTENTION', (T 'consigne_choix')) }
        if ($script:Execution.Pause) { return @('ATTENTION', (T 'consigne_pause')) }
        return @('INFO', (T 'consigne_encours' $phase))
    }
    if (Test-RedemarrageRequis) { return @('ATTENTION', (T 'redemarrage_attente')) }
    if ($script:Etat.Termine) { return @('OK', (T 'consigne_terminee')) }
    if ($script:Etat.Abandonne -and (Test-Avancement)) { return @('ATTENTION', (T 'consigne_abandonnee')) }
    if (-not $script:Session.Eleve) { return @('ERREUR', (T 'droits_requis')) }
    if (-not (Test-SessionPhase $phase $script:Session)) { return @('ATTENTION', (T 'consigne_session' $phase, (Get-TitreSession $phase))) }
    $etape = Get-EtapeSuivante $phase
    if ($etape -and (Get-Fiche $phase $etape.Id).Statut -eq 'erreur') { return @('ERREUR', (T 'consigne_erreur' $etape.Titre)) }
    if (-not $etape -and @(Get-EtapesDecochees $phase).Count -gt 0) { return @('ATTENTION', (T 'consigne_decochees' $phase)) }
    if ($phase -eq 4 -and (Test-PhaseSautee 4)) { return @('INFO', (T 'consigne_controle')) }
    return @('INFO', (T 'consigne_prete' $phase))
}

function Update-Affichage {
    if (-not (Test-Ui)) { return }
    $ui = $script:Ui
    $phase = [int]$script:Etat.Phase
    $actif = [bool]$script:Execution

    # Tuiles des phases
    foreach ($tuile in $ui.Tuiles) {
        $id = [int]$tuile.Tag
        $cle = 'phase_avenir'
        if ($id -lt $phase -or $script:Etat.Termine) { $cle = 'phase_faite' }
        elseif ($id -eq $phase) { $cle = 'phase_courante' }
        $sautee = Test-PhaseSautee $id
        if ($sautee) { $cle = 'phase_sautee' }
        $tuile.Text = '{0} - {1}{2}{3}' -f (T 'phase' $id), (T $cle), "`r`n", (Get-TitreSession $id)
        if ($id -eq $phase) { $tuile.BackColor = $script:Pal.Accent; $tuile.ForeColor = $script:Pal.AccentText }
        else { $tuile.BackColor = $script:Pal.Control; $tuile.ForeColor = $script:Pal.Text }
        if ($cle -eq 'phase_faite') { $tuile.ForeColor = $script:Pal.Success; $tuile.BackColor = $script:Pal.Control }
        if ($sautee) { $tuile.ForeColor = $script:Pal.Muted; $tuile.BackColor = $script:Pal.Control }
        $tuile.FlatAppearance.BorderColor = $script:Pal.Border
        if ($id -eq $script:PhaseVue) { $tuile.FlatAppearance.BorderColor = $script:Pal.Text }
        $case = $ui.CasesPhase | Where-Object { $_.Tag -eq $id }
        $case.Checked = -not $sautee
        $case.BackColor = $tuile.BackColor
        $case.Enabled = $script:Session.Eleve -and -not (Test-PhaseVerrouillee $id)
    }

    # Etapes de la phase affichee
    $selection = ''
    if ($ui.Liste.SelectedItems.Count -gt 0) { $selection = [string]$ui.Liste.SelectedItems[0].Name }
    $script:RemplissageListe = $true
    $ui.Liste.BeginUpdate()
    $ui.Liste.Items.Clear()
    foreach ($etape in @(Get-Etapes $script:PhaseVue)) {
        $fiche = Get-Fiche $script:PhaseVue $etape.Id
        $statut = [string]$fiche.Statut
        if ($statut -eq 'encours' -and -not $actif) { $statut = 'interrompue' }
        $libelle = T "statut_$statut"
        $decochee = Test-Decochee $script:PhaseVue $etape
        if ($decochee -and $statut -eq 'attente') { $libelle = T $(if ($etape.AutreWindows) { 'statut_autre_windows' } else { 'statut_decochee' }) }
        if ($fiche.Forcee -and $statut -ne 'attente') { $libelle += ' ' + (T 'suffixe_forcee') }
        $item = New-Object System.Windows.Forms.ListViewItem($libelle)
        $item.Name = $etape.Id
        $item.Checked = -not $decochee
        $item.Tag = $etape
        $item.ToolTipText = "$($etape.Id)`r`n$($fiche.Message)"
        [void]$item.SubItems.Add($etape.Titre)
        $duree = ''
        if ($fiche.Fin) { $duree = Format-Duree $fiche.Duree }
        [void]$item.SubItems.Add($duree)
        $item.ForeColor = switch ($statut) {
            'ok' { $script:Pal.Success } 'erreur' { $script:Pal.Warning }
            'attente' { $script:Pal.Muted } 'ignoree' { $script:Pal.Muted } 'encours' { $script:Pal.Text }
            default { $script:Pal.Caution }
        }
        [void]$ui.Liste.Items.Add($item)
        if ($etape.Id -eq $selection) { $item.Selected = $true }
        if ($statut -eq 'encours') { $item.EnsureVisible() }
    }
    $ui.Liste.EndUpdate()
    $script:RemplissageListe = $false

    # Consigne et boutons
    $consigne = Get-Consigne
    $ui.Consigne.Text = $consigne[1]
    $ui.Consigne.ForeColor = Get-CouleurNiveau $consigne[0]
    $commence = $script:Etat.Abandonne -and (Test-Avancement)
    foreach ($etape in @(Get-Etapes $phase)) { if ((Get-Fiche $phase $etape.Id).Statut -ne 'attente') { $commence = $true } }
    if ($commence) { $ui.Demarrer.Text = T 'reprendre' } else { $ui.Demarrer.Text = T 'demarrer' }
    $ui.Demarrer.Enabled = -not $actif -and -not $script:ErreurEtat -and -not $script:Etat.Termine -and (-not $Utilisateur -or (Get-EtapeSuivante $phase))
    $ui.Pause.Enabled = $actif -and -not $script:Execution.Pause -and -not $script:Execution.Cible
    $ui.Arreter.Enabled = $actif
    Update-BoutonsEtape
    Update-Progression
}

# Relancer : a tout moment. Forcer : moteur arrete. Toutes les phases dans les deux cas.
function Update-BoutonsEtape {
    $ui = $script:Ui
    $possible = -not $script:ErreurEtat -and $ui.Liste.SelectedItems.Count -gt 0 -and $script:Session.Eleve
    $ui.Relancer.Enabled = $possible -and -not $script:AbandonDemande -and -not ($script:Execution -and $script:Execution.EnQuestion)
    $ui.Forcer.Enabled = $possible -and -not $script:Execution
}

function Update-Progression {
    if (-not (Test-Ui)) { return }
    $phase = [int]$script:Etat.Phase
    $run = $script:Execution
    $etapes = @(Get-EtapesEnCache $phase | Where-Object { -not (Test-Exclue $phase $_) -or $StatutsFinis -contains (Get-Fiche $phase $_.Id).Statut })
    $faites = 0
    foreach ($etape in $etapes) { if ($StatutsFinis -contains (Get-Fiche $phase $etape.Id).Statut) { $faites++ } }
    $part = [double]$faites
    $texte = T 'progression' $faites, $etapes.Count
    if ($run -and $run.Proc) {
        if ($run.Progres -ge 0 -and -not $run.Cible) { $part += $run.Progres / 100.0 }
        $texte += '   |   ' + (T 'progression_etape' $run.Etape.Titre, (Format-Duree $run.Chrono.Elapsed.TotalSeconds))
        if ($run.Progres -ge 0) { $texte += "   |   $($run.Progres) %" }
    }
    $ratio = 0
    if ($etapes.Count -gt 0) { $ratio = [math]::Min(1.0, $part / $etapes.Count) }
    $script:Ui.Barre.Width = [int]($script:Ui.Barre.Parent.Width * $ratio)
    if ($script:Ui.Avancement.Text -ne $texte) { $script:Ui.Avancement.Text = $texte }
}

# Le minuteur passe souvent : la liste n'est relue du disque qu'au changement d'etape
function Get-EtapesEnCache([int]$Phase) {
    $cle = '{0}/{1}' -f $Phase, [bool]$script:Execution
    if ($script:Execution -and $script:Execution.Etape) { $cle += "/$($script:Execution.Etape.Id)" }
    if (-not $script:CacheEtapes -or $script:CacheEtapes.Cle -ne $cle -or -not $script:Execution) {
        $script:CacheEtapes = @{ Cle = $cle; Etapes = @(Get-Etapes $Phase) }
    }
    return $script:CacheEtapes.Etapes
}

function Open-JournalSelection {
    $fichier = ''
    if ($script:Ui.Liste.SelectedItems.Count -gt 0) {
        if ($script:Ui.Liste.SelectedItems[0].Name -eq $IdControle -and (Get-CompteRendu)) { Open-CompteRendu; return }
        $fichier = [string](Get-Fiche $script:PhaseVue $script:Ui.Liste.SelectedItems[0].Name).Journal
    }
    if ($fichier -and (Test-Path -LiteralPath $fichier)) { Start-Process -FilePath 'notepad.exe' -ArgumentList ('"{0}"' -f $fichier); return }
    $dossier = Get-DossierJournaux
    try {
        [void][System.IO.Directory]::CreateDirectory($dossier)
        Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $dossier)
    } catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn) }
}

# Dernier compte rendu ecrit par le controle final, ou texte vide
function Get-CompteRendu {
    $dossier = Join-Path $script:DataDir 'compte-rendu'
    if (-not (Test-Path -LiteralPath $dossier)) { return '' }
    return [string](Get-ChildItem -LiteralPath $dossier -Filter '*.html' -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
}

# Par l'explorateur : le navigateur ne s'ouvre pas avec les droits administrateur
function Open-CompteRendu {
    try { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f (Get-CompteRendu)) }
    catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn) }
}

# ---------------------------------------------------------------- Options de la preparation
# Images proposees pour l'ecran de verrouillage : '' = celle de reglages.json, '-' = aucune
function Get-ChoixVerrouillage {
    $defaut = ''
    foreach ($fichier in @((Join-Path (Get-DossierProgramme) 'reglages.json'), (Join-Path (Get-DossierScripts) 'reglages.json'))) {
        try {
            if (-not (Test-Path -LiteralPath $fichier)) { continue }
            $rubrique = (Read-Json $fichier).EcranVerrouillage
            if ($rubrique) { $defaut = [string]$rubrique.Image; break }
        } catch { }   # illisible : l'etape le signalera
    }
    if (-not $defaut) { $defaut = T 'verrouillage_aucun' }
    $choix = [ordered]@{ '' = @{ _name = T 'verrouillage_defaut' $defaut } }
    $images = @(Get-ChildItem -Path (Join-Path $script:DataDir 'ecran-verrouillage\*') -Include '*.jpg', '*.jpeg', '*.png' -File -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { $_.Name })
    $choisie = $script:Cfg.EcranVerrouillage
    if ($choisie -and $choisie -ne '-' -and $images -notcontains $choisie) { $images += $choisie }   # retiree du dossier : l'etape le dira
    foreach ($image in $images) { $choix[$image] = @{ _name = $image } }
    $choix['-'] = @{ _name = T 'verrouillage_aucun' }
    return $choix
}

function Show-OptionsPreparation {
    $form = New-BaseForm "$AppName - $(T 'options_titre')" 460 416
    $zone = New-Zone $form 12 12 436 248
    $lignes = @(
        @{ Cle = 'RepriseAuto'; Texte = T 'opt_reprise' }
        @{ Cle = 'RedemarrageAuto'; Texte = T 'opt_redemarrage' }
        @{ Cle = 'PopupAvertissement'; Texte = T 'opt_popup' }
        @{ Cle = 'ModeAuto'; Texte = T 'opt_auto' }
        @{ Cle = 'JournalDetaille'; Texte = T 'opt_detaille' }
    )
    $y = 8
    foreach ($ligne in $lignes) {
        $case = New-Check $zone $ligne.Texte 12 $y 412 $script:Cfg[$ligne.Cle]
        $case.Tag = $ligne.Cle
        $case.Add_CheckedChanged({ $script:Cfg[[string]$this.Tag] = $this.Checked; Save-Config })
        $y += 26
    }
    [void](New-Label $zone (T 'opt_delai') 12 146 270)
    $delais = [ordered]@{}
    foreach ($s in @(15, 30, 60, 120, 300)) { $delais["$s"] = @{ _name = "$s s" } }
    $choix = [string]$script:Cfg.DelaiRedemarrage
    if (-not $delais.Contains($choix)) { $delais[$choix] = @{ _name = "$choix s" } }
    $combo = New-Combo $zone $delais $choix 290 143 134
    $combo.Add_SelectedIndexChanged({ $script:Cfg.DelaiRedemarrage = [int]$this.Tag[$this.SelectedIndex]; Save-Config })

    [void](New-Label $zone (T 'opt_sonnerie') 12 180 170)
    $sons = [ordered]@{}
    foreach ($fichier in @(Get-Sonneries)) {
        $cle = 'son_ring'
        if ($fichier -like 'Alarm*') { $cle = 'son_alarme' }
        $sons[$fichier] = @{ _name = T $cle ([int]($fichier -replace '\D')) }
    }
    if ($sons.Count) {
        $choix = $script:Cfg.SonnerieFichier
        if (-not $sons.Contains($choix)) { $choix = @($sons.Keys)[0] }
        $combo = New-Combo $zone $sons $choix 186 177 134
        $combo.Add_SelectedIndexChanged({
            $script:Cfg.SonnerieFichier = [string]$this.Tag[$this.SelectedIndex]
            Save-Config
            if ($script:Lecteur) { Start-Sonnerie }   # une etape sonne : changer tout de suite
        })
        [void](New-Btn $zone (T 'ecouter') 328 175 96 28 { if (-not $script:Lecteur) { Start-Sonnerie -UneFois } })
    }

    [void](New-Label $zone (T 'opt_verrouillage') 12 214 170)
    $combo = New-Combo $zone (Get-ChoixVerrouillage) $script:Cfg.EcranVerrouillage 186 211 238
    $combo.Add_SelectedIndexChanged({ $script:Cfg.EcranVerrouillage = [string]$this.Tag[$this.SelectedIndex]; Save-Config })

    # Correction manuelle de l'avancement
    $zone = New-Zone $form 12 270 436 92
    [void](New-Label $zone (T 'forcer_phase') 12 15 170)
    $table = [ordered]@{}
    foreach ($p in $Phases) { $table["$($p.Id)"] = @{ _name = '{0} - {1}' -f $p.Id, (T "session_$($p.Id)") } }
    $script:ComboPhase = New-Combo $zone $table "$($script:Etat.Phase)" 186 12 238
    [void](New-Btn $zone (T 'appliquer') 186 50 116 30 { Set-PhaseManuelle ([int]$script:ComboPhase.Tag[$script:ComboPhase.SelectedIndex]) })
    [void](New-Btn $zone (T 'tout_effacer') 308 50 116 30 { Reset-Preparation })

    [void](New-Btn $form (T 'id_titre') 12 374 160 30 {
        if (-not (Test-ModificationPossible)) { return }
        if ([int]$script:Etat.Phase -eq 4) { [void](Show-Msg (T 'id_inutiles')); return }
        [void](Show-Identifiants $NomsIdentifiants (T 'id_modifier'))
    })
    [void](New-CloseBtn $form $form 352 374)
    Show-Dialog $form
    $form.Dispose()
}

# L'avancement ne se modifie que moteur arrete, avec les droits administrateur
function Test-ModificationPossible {
    if ($script:Execution) { [void](Show-Msg (T 'deja_en_cours') -Warn); return $false }
    if (-not $script:Session.Eleve) { [void](Show-Msg (T 'droits_requis') -Warn); return $false }
    return $true
}

function Set-PhaseManuelle([int]$Phase) {
    if (-not (Test-ModificationPossible)) { return }
    if ($script:ErreurEtat) { [void](Show-Msg $script:ErreurEtat -Warn); return }
    if ((Show-Danger (T 'forcer_titre' $Phase) (T 'forcer_confirmer' $Phase) @(T 'appliquer')) -ne 0) { return }
    try {
        if ($Phase -eq 4) { Clear-Identifiants }
        $script:Etat.Phase = $Phase
        if ($script:Etat['Sautees']) { $script:Etat['Sautees'].Remove("$Phase") }
        $script:Etat.Termine = $false
        $script:Etat.Abandonne = $false
        Write-Etat (Get-CheminEtat) $script:Etat
        $script:PhaseVue = $Phase
        Write-Journal 'ATTENTION' (T 'log_phase_forcee' $Phase)
        Update-AccesPoste
        Update-Affichage
    } catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn) }
}

# Remise a zero : l'ancien etat est garde sous un nom date
function Reset-Preparation {
    if (-not (Test-ModificationPossible)) { return }
    if ((Show-Danger (T 'effacer_titre') (T 'effacer_confirmer') @(T 'tout_effacer')) -ne 0) { return }
    try {
        Clear-Identifiants
        Clear-Progression $false
        Write-Journal 'ATTENTION' (T 'log_effacer')
        Update-AccesPoste
        Update-Affichage
    } catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn) }
}

# ---------------------------------------------------------------- Reset complet
# Bouton des Parametres : enleve du PC tout ce que le programme y a mis pour lui-meme, puis rouvre la fenetre d'installation.
# Seul InstallationPC.ps1 reste, dans son dossier. Ce que les etapes ont fait a Windows n'est pas annule.

# Autre copie ouverte sur ce PC : autre session, "Configurer mon poste", ou mise a jour en compte systeme
function Test-OuvertAilleurs {
    return [bool]@(Get-CimInstance Win32_Process -Filter "ProcessId <> $PID" -ErrorAction Stop | Where-Object { $_.CommandLine -and $_.CommandLine.IndexOf($SelfPath, [StringComparison]::OrdinalIgnoreCase) -ge 0 -and
        @('powershell.exe', 'pwsh.exe', [System.IO.Path]::GetFileName($SelfPath)) -contains $_.Name })
}

# Derniere release si elle est plus recente que ce programme, sinon $null
function Get-ReleasePlusRecente {
    $client = New-HttpClient 15
    try { $release = (Wait-Task ($client.GetStringAsync("$ApiUrl/releases/latest")) (T 'reset_recherche')) | ConvertFrom-Json }
    finally { $client.Dispose() }
    $derniere = ConvertTo-Version $release.tag_name
    if (-not $derniere) { throw "Etiquette illisible : $($release.tag_name)" }
    if ($derniere -gt (ConvertTo-Version $Version)) { return $release }
    return $null
}

# Remplace InstallationPC.ps1 par cette release, sans relancer le programme (Install-Update le relance)
function Save-Release($Release) {
    $nouveau = "$SelfPath.new"
    $nom = $AppName + [System.IO.Path]::GetExtension($SelfPath)
    $client = New-HttpClient 120
    try {
        $adresses = foreach ($fichier in $nom, "$nom.sha256") {
            $adresse = Get-AssetUrl $Release $fichier
            if (-not $adresse) { throw (T 'upd_no_asset' $fichier) }
            $adresse
        }
        [System.IO.File]::WriteAllBytes($nouveau, (Wait-Task ($client.GetByteArrayAsync($adresses[0])) (T 'upd_downloading')))
        $somme = Wait-Task ($client.GetStringAsync($adresses[1])) (T 'upd_downloading')
        if ($somme -notmatch '\b[0-9A-Fa-f]{64}\b' -or $Matches[0] -ne (Get-Sha256 $nouveau)) { throw (T 'upd_bad_hash') }
        Test-Download $nouveau
        if ($IsExe) {   # un exe ouvert ne se remplace pas, mais se renomme
            Remove-Item -LiteralPath "$SelfPath.bak" -Force -ErrorAction SilentlyContinue
            [System.IO.File]::Move($SelfPath, "$SelfPath.bak")
            [System.IO.File]::Move($nouveau, $SelfPath)
        } else { [System.IO.File]::Replace($nouveau, $SelfPath, "$SelfPath.bak") }
    } finally {
        $client.Dispose()
        Remove-Item -LiteralPath $nouveau -Force -ErrorAction SilentlyContinue
    }
}

# Fichiers que le depot ne rendra pas : poses a la main sur ce PC, ou modifies depuis leur telechargement
function Get-FichiersPerso {
    $connus = (Read-SuiviDepot).Ressources
    foreach ($fichier in @(Get-FichiersRessources $script:DataDir)) {
        if (-not $connus[$fichier.Nom] -or $connus[$fichier.Nom] -ne (Get-Sha256 $fichier.Chemin)) { Join-Path $DataFolderName $fichier.Nom }
    }
    $programme = Get-DossierProgramme
    foreach ($fichier in @(Get-FichiersRelatifs (Join-Path $programme 'softwares'))) { Join-Path 'softwares' $fichier.Nom }
    if (Test-Path -LiteralPath (Join-Path $programme 'reglages.json')) { 'reglages.json' }
}

# Comptes qui ont un profil sur ce PC : Sid, Nom, et Ouvert si "Configurer mon poste" y a deja servi
function Get-ComptesPoste {
    $comptes = foreach ($cle in Get-ChildItem -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' | Where-Object { $_.PSChildName -match '^S-1-(5-21|12-1)-[\d-]+$' }) {
        $dossier = [string]$cle.GetValue('ProfileImagePath')
        if (-not $dossier -or -not (Test-Path -LiteralPath $dossier)) { continue }
        $nom = Split-Path -Leaf $dossier
        try { $nom = (New-Object System.Security.Principal.SecurityIdentifier($cle.PSChildName)).Translate([System.Security.Principal.NTAccount]).Value -replace "^$([regex]::Escape($env:COMPUTERNAME))\\", '' } catch { }   # compte supprime, ou domaine injoignable
        [pscustomobject]@{ Sid = $cle.PSChildName; Nom = $nom; Ouvert = Test-Path -LiteralPath (Join-Path $dossier 'AppData\Local\InstallationPC') }
    }
    return @($comptes | Sort-Object Nom)
}

# Liste a cocher, rien de coche au depart. Retourne @{ Programme; Comptes }, ou $null si on annule.
function Show-ChoixReset {
    $comptes = @(Get-ComptesPoste)
    $ui = @{ Choix = $null }
    $form = New-BaseForm "$AppName - $(T 'reset_bouton')" 480 420
    $form.MinimizeBox = $false
    [void](New-Label $form (T 'reset_choix') 16 12 448)
    $zone = New-Zone $form 12 42 456 58
    $ui.Programme = New-Check $zone $AppName 12 6 432 $false
    [void](New-Label $zone (T 'reset_choix_programme') 30 30 414 -Muted)
    $zone = New-Zone $form 12 108 456 254
    $ui.Tous = New-Check $zone (T 'reset_choix_tous') 12 6 432 $false
    $ui.Tous.AutoCheck = $false   # coche, vide, ou a moitie si une partie des comptes est cochee
    [void](New-Label $zone (T 'reset_choix_aide') 30 30 414 -Muted)
    $liste = New-Object System.Windows.Forms.CheckedListBox
    $liste.CheckOnClick = $true
    $liste.BorderStyle = 'FixedSingle'
    $liste.IntegralHeight = $false
    $liste.BackColor = $script:Pal.Control
    $liste.ForeColor = $script:Pal.Text
    foreach ($compte in $comptes) { [void]$liste.Items.Add($(if ($compte.Ouvert) { $compte.Nom } else { T 'reset_jamais' $compte.Nom })) }
    $ui.Liste = Add-Control $zone $liste 30 58 414 184
    $ui.Tous.Enabled = $comptes.Count -gt 0
    $ui.Suite = New-Btn $form (T 'poste_continuer') 298 374 170 34 {
        $ui.Choix = @{ Programme = $ui.Programme.Checked; Comptes = @($ui.Liste.CheckedIndices | ForEach-Object { $comptes[$_] }) }
        $this.FindForm().Close()
    }
    $ui.Suite.ForeColor = $script:Pal.Warning
    $ui.Suite.FlatAppearance.BorderColor = $script:Pal.Warning
    $annuler = New-Btn $form (T 'annuler') 12 374 110 34 -Primary
    $annuler.DialogResult = 'Cancel'
    $ui.Maj = {
        param([int]$nombre)
        $ui.Tous.CheckState = if (-not $nombre) { 'Unchecked' } elseif ($nombre -eq $ui.Liste.Items.Count) { 'Checked' } else { 'Indeterminate' }
        $ui.Suite.Enabled = $ui.Programme.Checked -or $nombre -gt 0
    }
    $ui.Programme.Add_CheckedChanged({ & $ui.Maj $ui.Liste.CheckedItems.Count })
    $liste.Add_ItemCheck({   # appele juste avant le changement
        $nombre = $this.CheckedItems.Count
        if ($_.NewValue -eq 'Checked') { $nombre++ } else { $nombre-- }
        & $ui.Maj $nombre
    })
    $ui.Tous.Add_Click({
        $cocher = $ui.Tous.CheckState -ne 'Checked'
        for ($i = 0; $i -lt $ui.Liste.Items.Count; $i++) { if ($ui.Liste.GetItemChecked($i) -ne $cocher) { $ui.Liste.SetItemChecked($i, $cocher) } }
    })
    & $ui.Maj 0
    $form.CancelButton = $annuler
    $form.ActiveControl = $annuler
    Show-Dialog $form
    $form.Dispose()
    return $ui.Choix
}

# Demande a "Configurer mon poste" de ces comptes de repartir de zero a sa prochaine ouverture
function Set-ResetComptes($Comptes) {
    $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64')
    try {
        $cle = $base.CreateSubKey("$CleRegistre\$CleResets")
        $date = (Get-Date).ToString('yyyyMMdd-HHmmss')
        foreach ($compte in $Comptes) { $cle.SetValue($compte.Sid, $date) }
        $cle.Dispose()
    } finally { $base.Dispose() }
}

function Invoke-ResetComplet {
    if ($IsIse -or -not (Test-ModificationPossible)) { return }
    try {
        $demande = Show-ChoixReset
        if (-not $demande) { return }
        $liste = { param($Lignes) @(@($Lignes | Select-Object -First 8 | ForEach-Object { "- $_" }) + @(if (@($Lignes).Count -gt 8) { T 'reset_suite' (@($Lignes).Count - 8) })) -join "`r`n" }
        $texteComptes = ''
        if ($demande.Comptes) { $texteComptes = (T 'reset_texte_comptes') + "`r`n" + (& $liste @($demande.Comptes | ForEach-Object { $_.Nom })) }

        if (-not $demande.Programme) {
            if ((Show-Danger (T 'reset_titre_comptes') ($texteComptes + "`r`n`r`n" + (T 'reset_texte_reste')) @(T 'reset_bouton')) -ne 0) { return }
            Set-ResetComptes $demande.Comptes
            Write-Journal 'ATTENTION' (T 'log_reset_comptes' (@($demande.Comptes | ForEach-Object { $_.Nom }) -join ', '))
            [void](Show-Msg (T 'reset_comptes_fait'))
            return
        }

        if (Test-OuvertAilleurs) { [void](Show-Msg (T 'reset_ouvert') -Warn); return }
        $release = $null
        try { $release = Get-ReleasePlusRecente }
        catch { if (-not (Show-Msg (T 'reset_maj_echec' $_.Exception.GetBaseException().Message) -YesNo -Warn)) { return } }
        $version = $Version
        if ($release) {
            $nouvelle = "$(ConvertTo-Version $release.tag_name)"
            $choix = Show-ChoixTriple (T 'reset_bouton') (T 'reset_maj' $nouvelle, $Version) (T 'reset_maj_oui' $nouvelle) (T 'reset_maj_non' $Version)
            if ($choix -eq 2) { return }
            if ($choix -eq 0) { $version = $nouvelle } else { $release = $null }
        }

        $texte = (T 'reset_texte' $version)
        if ($texteComptes) { $texte += "`r`n`r`n" + $texteComptes }
        $texte += "`r`n`r`n" + (T 'reset_texte_reste')
        $perso = @(Get-FichiersPerso)
        if ($perso) { $texte += "`r`n`r`n" + (T 'reset_perso') + "`r`n" + (& $liste $perso) }
        if ((Show-Danger (T 'reset_titre') $texte @(T 'reset_bouton')) -ne 0) { return }

        if ($release) {
            try { Save-Release $release }
            catch { [void](Show-Msg (T 'reset_maj_ratee' $_.Exception.GetBaseException().Message) -Warn); return }
        }
        if ((Test-OuvertAilleurs) -or -not (Lock-Machine)) { [void](Show-Msg (T 'reset_ouvert') -Warn); return }
        $echecs = @(Clear-Poste $demande.Comptes)
    } catch {   # avant Clear-Poste, ou dossier de donnees utilise : rien n'est efface
        Unlock-Machine
        [void](Show-Msg (T 'reset_impossible' $_.Exception.GetBaseException().Message) -Warn)
        return
    }
    Unlock-Machine
    if ($echecs) { [void](Show-Msg ((T 'reset_partiel') + "`r`n`r`n" + ($echecs -join "`r`n")) -Warn) }
    Start-App -Path $SelfPath
    Stop-App
}

# Efface tout ce que le programme a mis sur le PC pour lui-meme. Retourne ce qui n'a pas pu etre efface.
# Leve une erreur, sans avoir rien change, si le dossier de donnees est utilise.
# $Comptes : ceux dont "Configurer mon poste" repart aussi de zero
function Clear-Poste($Comptes) {
    $script:Secrets = @()
    # Renommer d'abord : echoue si un fichier est ouvert, et plus rien ne peut lire un etat a moitie efface
    $ancien = "$($script:DataDir).efface-$((Get-Date).ToString('yyyyMMdd-HHmmss'))"
    [System.IO.Directory]::Move($script:DataDir, $ancien)
    $script:CanSave = $false   # a partir d'ici, ni Write-Journal ni Save-Config : ils recreeraient le dossier

    $programme = Get-DossierProgramme
    $actions = @(
        {   # Registre. La cle volatile d'abord : sans elle, la GPO reinstallerait le programme pendant que la fenetre d'installation attend
            $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64')
            try {
                $cle = $base.CreateSubKey($CleRegistre)
                $cle.CreateSubKey($CleReset, [Microsoft.Win32.RegistryKeyPermissionCheck]::Default, [Microsoft.Win32.RegistryOptions]::Volatile).Dispose()
                foreach ($nom in $cle.GetValueNames()) { $cle.DeleteValue($nom, $false) }
                foreach ($nom in $cle.GetSubKeyNames()) { if ($nom -notin $CleReset, $CleResets) { $cle.DeleteSubKeyTree($nom, $false) } }
                $cle.Dispose()
            } finally { $base.Dispose() }
        }
        { if ($Comptes) { Set-ResetComptes $Comptes } }
        {   # Taches planifiees et leur dossier
            $service = New-Object -ComObject Schedule.Service
            $service.Connect()
            try { $dossier = $service.GetFolder($DossierTaches) } catch { return }   # deja absent
            foreach ($tache in @($dossier.GetTasks(1))) { $dossier.DeleteTask($tache.Name, 0) }
            $service.GetFolder('\').DeleteFolder($DossierTaches.TrimStart('\'), 0)
        }
        {   # Ouverture automatique de session preparee par la phase 1, pas encore utilisee : son mot de passe est dans Windows
            if ([int]$script:Etat.Phase -gt 2 -or (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon').AutoAdminLogon -ne '1') { return }
            $etape = Join-Path $ancien 'scripts\phase2\010-fin-connexion-auto.ps1'
            if (-not (Test-Path -LiteralPath $etape)) { return }
            $sortie = @(& $PowerShellExe -NoProfile -ExecutionPolicy Bypass -File $etape 2>&1)
            if ($LASTEXITCODE -ne 0) { throw "010-fin-connexion-auto : $($sortie -join ' ')" }
        }
    )
    # Raccourcis du dossier et du demarrage du profil Default (phase 4), et fichiers a cote du programme
    $default = [string](Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' -ErrorAction SilentlyContinue).Default
    $chemins = @(
        "$programme\$AppName.lnk", "$programme\$NomLienUtilisateur", "$programme\reglages.json", "$programme\softwares", "$SelfPath.bak"
        $ancien
    )
    if ($default) { $chemins += "$default\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\$NomLienUtilisateur" }
    # Les raccourcis du menu Demarrer et du Bureau restent, avec l'icone de PowerShell : la leur est effacee. L'installation la remet.
    $actions += {
        $menu = [Environment]::GetFolderPath('CommonPrograms')
        $shell = New-Object -ComObject WScript.Shell
        foreach ($chemin in (Get-CheminRaccourci), "$menu\$StartMenuName.lnk", "$menu\$NomLienUtilisateur") {
            if (-not (Test-Path -LiteralPath $chemin)) { continue }
            $lien = $shell.CreateShortcut($chemin)
            $lien.IconLocation = "$PowerShellExe,0"
            $lien.Save()
            Update-IconeBureau $chemin
        }
    }

    foreach ($action in $actions) { try { $null = & $action } catch { $_.Exception.GetBaseException().Message } }
    foreach ($chemin in $chemins) {
        try { if (Test-Path -LiteralPath $chemin) { Remove-Item -LiteralPath $chemin -Recurse -Force -ErrorAction Stop } }
        catch { "$chemin : $($_.Exception.GetBaseException().Message)" }
    }
}

# Vrai entre un reset complet et l'installation suivante, ou le prochain redemarrage de Windows
function Test-ResetEnAttente {
    $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64')
    try {
        $cle = $base.OpenSubKey("$CleRegistre\$CleReset")
        if ($cle) { $cle.Dispose(); return $true }
        return $false
    } finally { $base.Dispose() }
}

# ---------------------------------------------------------------- Installation sur le poste
function Get-DossierProgramme { (Split-Path -Parent $SelfPath).TrimEnd('\') }
function Test-Prepare([string]$Dossier) {
    $etat = "$Dossier\$DataFolderName\etat.json"   # pas de Join-Path : le disque peut avoir disparu
    return [System.IO.File]::Exists($etat) -or [System.IO.File]::Exists("$etat.bak")
}

# Dossier ou le programme est deja installe sur ce poste, '' sinon. HKLM : seul un administrateur peut l'ecrire.
# $Registre : ne croire que lui. Un utilisateur peut avoir cree le dossier par defaut avant l'installation.
function Get-DossierInstalle([switch]$Registre) {
    $dossier = ''
    try {
        $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64')
        $cle = $base.OpenSubKey($CleRegistre)
        if ($cle) { $dossier = [string]$cle.GetValue('Dossier'); $cle.Dispose() }
        $base.Dispose()
    } catch { }
    foreach ($candidat in @($dossier) + @(if (-not $Registre) { $InstallFolder })) {   # le second : installe avant le choix du dossier
        if ($candidat -and (Test-Prepare $candidat)) { return $candidat.TrimEnd('\') }
    }
    return ''
}

function Save-DossierInstalle([string]$Dossier) {
    $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64')
    try {
        $cle = $base.CreateSubKey($CleRegistre)
        $cle.SetValue('Dossier', $Dossier)
        $cle.DeleteSubKey($CleReset, $false)   # le PC n'attend plus d'installation
        $cle.Dispose()
    } finally { $base.Dispose() }
}

# 'interne', 'externe' ou 'inconnu'. Un disque dur USB se declare fixe : regarder comment il est branche.
function Get-TypeDisque([string]$Racine) {
    $lecteur = [System.IO.DriveInfo]$Racine
    if ($lecteur.DriveType -ne 'Fixed') { return 'externe' }
    if ($lecteur.Name -eq "$env:SystemDrive\") { return 'interne' }
    if (-not $script:TypesDisque) { $script:TypesDisque = @{} }
    if (-not $script:TypesDisque[$lecteur.Name]) {
        $type = 'inconnu'
        try {
            $disque = Get-Partition -DriveLetter $lecteur.Name[0] -ErrorAction Stop | Get-Disk -ErrorAction Stop
            $type = 'interne'
            if (@('USB', 'SD', 'MMC', '1394') -contains [string]$disque.BusType) { $type = 'externe' }
        } catch { }
        $script:TypesDisque[$lecteur.Name] = $type
    }
    return $script:TypesDisque[$lecteur.Name]
}

# Le dossier peut-il etre verrouille sans bloquer d'autres fichiers ? Il est vide, ou deja au programme.
function Test-DossierLibre([string]$Dossier) {
    if (-not (Test-Path -LiteralPath $Dossier)) { return $true }
    if ($Dossier -eq $InstallFolder -or (Test-Path -LiteralPath (Join-Path $Dossier $DataFolderName))) { return $true }
    $connus = @("$AppName.ps1", "$AppName.exe", 'Lancer.cmd', 'softwares', 'reglages.json', 'docs', 'README.md', 'LICENSE', '.github', '.gitignore', '.gitattributes')
    return -not (Get-ChildItem -LiteralPath $Dossier -Force -ErrorAction SilentlyContinue | Where-Object { $connus -notcontains $_.Name })
}

# Raison de refuser un dossier d'installation (cle d'un texte), '' s'il convient.
# La tache planifiee y lance des scripts en administrateur : le dossier doit etre toujours present et protegeable.
function Get-RefusDossier([string]$Dossier) {
    if ($Dossier.StartsWith('\\')) { return 'dossier_reseau' }
    if ($Dossier -notmatch '^[A-Za-z]:(\\[\p{L}\p{N} _.()-]+)+\\?$' -or $Dossier -match '\\\.{1,2}(\\|$)|[ .](\\|$)' -or $Dossier.Length -gt 100) { return 'dossier_invalide' }
    $dossier = $Dossier.TrimEnd('\')
    $racine = $dossier.Substring(0, 3)
    $lecteur = [System.IO.DriveInfo]$racine
    if ($lecteur.DriveType -eq 'Network') { return 'dossier_reseau' }
    if ($lecteur.DriveType -eq 'NoRootDirectory' -or -not $lecteur.IsReady) { return 'dossier_disque_absent' }
    if ((Get-TypeDisque $racine) -eq 'externe') { return 'dossier_externe' }
    if (@('NTFS', 'ReFS') -notcontains $lecteur.DriveFormat) { return 'dossier_format' }   # pas de droits sur les autres formats

    $profils = Split-Path -Parent $env:PUBLIC
    foreach ($interdit in $env:SystemRoot, $profils, $env:TEMP) {
        if ($interdit -and "$dossier\".StartsWith($interdit.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return 'dossier_interdit' }
    }
    foreach ($interdit in $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData) {
        if ($interdit -and $dossier -eq $interdit.TrimEnd('\')) { return 'dossier_interdit' }
    }
    # Un lien vers un autre dossier contournerait ces controles
    for ($parent = $dossier; $parent.Length -gt 3; $parent = Split-Path -Parent $parent) {
        if (-not (Test-Path -LiteralPath $parent)) { continue }
        $element = Get-Item -LiteralPath $parent -Force
        if (-not $element.PSIsContainer -or ($element.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { return 'dossier_interdit' }
    }
    if (-not (Test-DossierLibre $dossier)) { return 'dossier_occupe' }
    return ''
}

# Fenetre de l'Explorateur Windows pour choisir un dossier. Retourne '' si on annule.
# .NET Framework ne propose que l'ancienne fenetre en arborescence : l'appeler directement.
function Select-Dossier($Fenetre, [string]$Titre, [string]$Depart) {
    if (-not ('ChoixDossier' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class ChoixDossier {
    [ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellItem {
        void BindToHandler(IntPtr contexte, ref Guid type, ref Guid iid, out IntPtr objet);
        void GetParent(out IShellItem parent);
        void GetDisplayName(uint forme, [MarshalAs(UnmanagedType.LPWStr)] out string nom);
    }
    // Toutes les methodes jusqu'a GetResult sont declarees : leur ordre compte
    [ComImport, Guid("42F85136-DB7E-439C-85F1-E4075D135FC8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IFileDialog {
        [PreserveSig] int Show(IntPtr parent);
        void SetFileTypes(uint nombre, IntPtr types);
        void SetFileTypeIndex(uint index);
        void GetFileTypeIndex(out uint index);
        void Advise(IntPtr evenements, out uint cookie);
        void Unadvise(uint cookie);
        void SetOptions(uint options);
        void GetOptions(out uint options);
        void SetDefaultFolder(IShellItem dossier);
        void SetFolder(IShellItem dossier);
        void GetFolder(out IShellItem dossier);
        void GetCurrentSelection(out IShellItem element);
        void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string nom);
        void GetFileName([MarshalAs(UnmanagedType.LPWStr)] out string nom);
        void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string titre);
        void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string texte);
        void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string texte);
        void GetResult(out IShellItem element);
    }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHCreateItemFromParsingName(string chemin, IntPtr contexte, ref Guid iid, out IShellItem element);

    public static string Choisir(IntPtr parent, string titre, string depart) {
        object com = Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("DC1C5A9C-E88A-4DDE-A5A1-60F82A20AEF7")));
        try {
            IFileDialog fenetre = (IFileDialog)com;
            uint options;
            fenetre.GetOptions(out options);
            fenetre.SetOptions(options | 0x20 | 0x40 | 0x8 | 0x2000000);   // dossiers, vrais chemins, dossier courant garde, hors des elements recents
            fenetre.SetTitle(titre);
            IShellItem element;
            if (!String.IsNullOrEmpty(depart)) {
                Guid iid = typeof(IShellItem).GUID;
                SHCreateItemFromParsingName(depart, IntPtr.Zero, ref iid, out element);
                fenetre.SetFolder(element);
            }
            int code = fenetre.Show(parent);
            if (code == unchecked((int)0x800704C7)) return "";   // annule
            Marshal.ThrowExceptionForHR(code);
            string chemin;
            fenetre.GetResult(out element);
            element.GetDisplayName(0x80058000, out chemin);   // chemin complet
            return chemin;
        } finally { Marshal.FinalReleaseComObject(com); }
    }
}
'@
    }
    # Ouvrir au dossier existant le plus proche
    while ($Depart -and -not [System.IO.Directory]::Exists($Depart)) {
        try { $Depart = [System.IO.Path]::GetDirectoryName($Depart) } catch { $Depart = '' }   # chemin mal ecrit
    }
    return [ChoixDossier]::Choisir($Fenetre.Handle, $Titre, $Depart)
}

# Premier lancement : confirmation et choix du dossier. Retourne le dossier, '' si on annule.
function Show-PremiereInstallation {
    $etat = @{ Dossier = '' }
    $form = New-BaseForm $AppName 580 324
    $form.MinimizeBox = $false
    [void](New-Label $form (T 'poste_confirmer' $env:COMPUTERNAME) 16 14 548 108)
    [void](New-Label $form (T 'dossier_label') 16 130 548)
    $etat.Texte = New-TextBox $form $InstallFolder 16 154 424
    [void](New-Btn $form (T 'browse') 448 152 116 28 {
        try { $dossier = Select-Dossier $this.FindForm() (T 'dossier_label') $etat.Texte.Text.Trim() }
        catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn); return }
        if ($dossier) {
            # Un dossier deja utilise : installer dans un sous-dossier
            if ($dossier.Length -le 3 -or -not (Test-DossierLibre $dossier)) { $dossier = Join-Path $dossier $AppName }
            $etat.Texte.Text = $dossier
        }
    })
    $etat.Message = New-Label $form '' 16 188 548 76
    $etat.Message.ForeColor = $script:Pal.Warning
    $etat.Retour = New-Btn $form (T 'dossier_defaut') 16 276 170 34 { $etat.Texte.Text = $InstallFolder }
    $etat.Installer = New-Btn $form (T 'btn_install') 228 276 210 34 {
        $dossier = $etat.Texte.Text.Trim().TrimEnd('\')
        if (Get-RefusDossier $dossier) { & $etat.Controle; return }   # le disque a pu changer depuis la saisie
        if ($dossier -ne $InstallFolder -and -not (Show-Msg (T 'dossier_confirmer' $dossier, $InstallFolder) -YesNo -Warn)) { return }
        $etat.Dossier = $dossier
        $this.FindForm().Close()
    } -Primary
    $annuler = New-Btn $form (T 'annuler') 446 276 118 34
    $annuler.DialogResult = 'Cancel'
    $etat.Controle = {
        $dossier = $etat.Texte.Text.Trim().TrimEnd('\')
        $refus = Get-RefusDossier $dossier
        $etat.Installer.Enabled = -not $refus
        $etat.Retour.Visible = $dossier -ne $InstallFolder
        $etat.Message.Text = ''
        if ($refus) { $etat.Message.Text = T $refus }
        elseif ($dossier -ne $InstallFolder) { $etat.Message.Text = '{0} {1}' -f [char]0x26A0, (T 'dossier_different' $InstallFolder) }
    }
    $etat.Texte.Add_TextChanged({ & $etat.Controle })
    & $etat.Controle
    $form.AcceptButton = $etat.Installer
    $form.CancelButton = $annuler
    $form.ActiveControl = $etat.Installer
    Show-Dialog $form
    $form.Dispose()
    return $etat.Dossier
}

# Lance une autre copie de l'application. $false en cas d'echec ou d'UAC refuse.
function Start-Copie([switch]$Eleve, [string]$Options = '-OuvertureSession') {
    $params = @{ FilePath = $SelfPath; ErrorAction = 'Stop' }
    if (-not $IsExe) {
        $params.FilePath = $PowerShellExe
        $params.ArgumentList = "$(Get-ScriptArguments $SelfPath) $Options".Trim()
        $params.WindowStyle = 'Hidden'
    } elseif ($Options) { $params.ArgumentList = $Options }
    if ($Eleve) { $params.Verb = 'RunAs' }
    try { Start-Process @params; return $true } catch { return $false }
}

# Relance l'application avec les droits administrateur (UAC)
function Start-Eleve {
    $options = ''
    if ($script:OuvertureSession) { $options += ' -OuvertureSession' }
    if ($Updated) { $options += ' -Updated' }
    return (Start-Copie -Eleve -Options $options.Trim())
}

# Lecture seule pour les utilisateurs : la tache lance ces scripts en administrateur
# Les droits sont ecrits en entier : icacls /inheritance:r peut garder "Utilisateurs authentifies : modification", herite de C:\
function Set-DroitsDossier([string]$Dossier, [hashtable]$Droits) {
    $acces = New-Object System.Security.AccessControl.DirectorySecurity
    $acces.SetAccessRuleProtection($true, $false)
    foreach ($sid in $Droits.Keys) {
        $compte = New-Object System.Security.Principal.SecurityIdentifier($sid)
        $acces.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($compte, $Droits[$sid], 'ContainerInherit, ObjectInherit', 'None', 'Allow')))
    }
    (New-Object System.IO.DirectoryInfo($Dossier)).SetAccessControl($acces)
}

function Protect-Dossier([string]$Dossier) {
    Set-DroitsDossier $Dossier @{ 'S-1-5-18' = 'FullControl'; 'S-1-5-32-544' = 'FullControl'; 'S-1-5-32-545' = 'ReadAndExecute' }
}

# Vrai si seuls SYSTEM et les administrateurs peuvent ecrire
function Test-DossierProtege([string]$Dossier) {
    $ecriture = [System.Security.AccessControl.FileSystemRights]'Write, Delete, DeleteSubdirectoriesAndFiles, ChangePermissions, TakeOwnership'
    foreach ($regle in (New-Object System.IO.DirectoryInfo($Dossier)).GetAccessControl('Access').GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])) {
        if ($regle.AccessControlType -eq 'Allow' -and @('S-1-5-18', 'S-1-5-32-544') -notcontains $regle.IdentityReference.Value -and ($regle.FileSystemRights -band $ecriture)) { return $false }
    }
    return $true
}

# Protege le dossier du programme. Ses dossiers parents, par exemple C:\sources, restent ouverts aux utilisateurs :
# ils ne peuvent seulement plus etre renommes ni supprimes. Sans -Toujours, ne corrige que ce qui est encore modifiable.
function Protect-Programme([string]$Dossier, [switch]$Toujours) {
    if ($Toujours -or -not (Test-DossierProtege $Dossier)) { Protect-Dossier $Dossier }
    $parents = @()   # du plus haut au plus bas
    for ($parent = Split-Path -Parent $Dossier; $parent.Length -gt 3; $parent = Split-Path -Parent $parent) { $parents = @($parent) + $parents }
    try { Restore-DroitsParents $parents } catch { Write-Journal 'ATTENTION' (T 'log_droits_parents' $_.Exception.GetBaseException().Message) }
    foreach ($parent in $parents) { Protect-Parent $parent }
}

# De la 1.15.0 a la 1.21.6, un dossier parent qui ne contenait que le programme passait en lecture seule pour les utilisateurs.
# Lui rend les droits d'un dossier normal, une seule fois par PC, et seulement si ses droits sont exactement ceux poses par le programme.
function Restore-DroitsParents([string[]]$Parents) {
    $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64')
    try {
        $cle = $base.CreateSubKey($CleRegistre)
        try {
            if ($cle.GetValue('DroitsParents')) { return }
            # Pas encore installe sur ce PC : les droits presents ne viennent pas du programme
            if ($cle.GetValue('Dossier')) {
                foreach ($parent in $Parents) {
                    if (-not (Test-DroitsProgramme $parent)) { continue }
                    Restore-DroitsNormaux $parent
                }
            }
            $cle.SetValue('DroitsParents', 1)
        } finally { $cle.Dispose() }
    } finally { $base.Dispose() }
}

# Vrai si les droits sont ceux de Protect-Dossier, sans rien de plus ni de moins
function Test-DroitsProgramme([string]$Dossier) {
    $acces = (New-Object System.IO.DirectoryInfo($Dossier)).GetAccessControl('Access')
    if (-not $acces.AreAccessRulesProtected) { return $false }
    $lus = @($acces.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) | ForEach-Object {
        "$($_.IdentityReference.Value) $([int]$_.FileSystemRights) $($_.InheritanceFlags) $($_.PropagationFlags) $($_.AccessControlType)" } | Sort-Object)
    $poses = @(@{ 'S-1-5-18' = 2032127; 'S-1-5-32-544' = 2032127; 'S-1-5-32-545' = 1179817 }.GetEnumerator() | ForEach-Object {   # controle total, lecture et execution
        "$($_.Key) $($_.Value) ContainerInherit, ObjectInherit None Allow" } | Sort-Object)
    return ($lus -join '|') -eq ($poses -join '|')
}

# Copie les droits d'un dossier neuf cree au meme endroit, deja passe par Protect-Parent : le dossier n'est renommable a aucun moment
function Restore-DroitsNormaux([string]$Dossier) {
    $modele = [System.IO.Directory]::CreateDirectory((Join-Path (Split-Path -Parent $Dossier) "$AppName-$([guid]::NewGuid().ToString('N'))"))
    try {
        Protect-Parent $modele.FullName
        $acces = New-Object System.Security.AccessControl.DirectorySecurity
        $acces.SetSecurityDescriptorSddlForm($modele.GetAccessControl('Access').GetSecurityDescriptorSddlForm('Access'), 'Access')
        (New-Object System.IO.DirectoryInfo($Dossier)).SetAccessControl($acces)
    } finally { $modele.Delete() }
}

# Dossier parent, par exemple C:\sources : un utilisateur garde ses droits sur le contenu,
# mais ne peut plus renommer ni supprimer le dossier lui-meme, pour mettre un autre programme a la place.
function Protect-Parent([string]$Dossier) {
    $surs = @('S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')   # systeme, administrateurs, TrustedInstaller
    $interdits = [System.Security.AccessControl.FileSystemRights]'Delete, DeleteSubdirectoriesAndFiles, ChangePermissions, TakeOwnership'
    $sid = [System.Security.Principal.SecurityIdentifier]
    $info = New-Object System.IO.DirectoryInfo($Dossier)
    $acces = $info.GetAccessControl('Access, Owner')
    $trop = {
        foreach ($regle in $acces.GetAccessRules($true, $true, $sid)) {
            if ($regle.AccessControlType -eq 'Allow' -and $surs -notcontains $regle.IdentityReference.Value -and
                -not ($regle.PropagationFlags -band [System.Security.AccessControl.PropagationFlags]::InheritOnly) -and ($regle.FileSystemRights -band $interdits)) { $regle }
        }
    }
    # Le proprietaire d'un dossier peut toujours en changer les droits
    $proprietaire = $surs -notcontains $acces.GetOwner($sid).Value
    if (-not $proprietaire -and -not @(& $trop)) { return }
    if ($proprietaire) { $acces.SetOwner((New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544'))) }
    if (-not $acces.AreAccessRulesProtected) {   # les droits herites de C:\ deviennent ceux du dossier, pour pouvoir les corriger
        $acces.SetAccessRuleProtection($true, $true)
        $info.SetAccessControl($acces)
        $acces = $info.GetAccessControl('Access, Owner')
    }
    foreach ($regle in @(& $trop)) {
        $compte = $regle.IdentityReference
        $acces.RemoveAccessRuleSpecific($regle)
        $reste = $regle.FileSystemRights -band (-bnot $interdits)
        if ($reste) { $acces.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($compte, $reste, 'None', 'None', 'Allow'))) }
        if ($regle.InheritanceFlags -ne 'None') {
            $acces.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($compte, $regle.FileSystemRights, $regle.InheritanceFlags, ($regle.PropagationFlags -bor [System.Security.AccessControl.PropagationFlags]::InheritOnly), 'Allow')))
        }
    }
    $info.SetAccessControl($acces)
}

# Remplace le dossier scripts en entier : pas d'ancienne etape oubliee. L'ancien devient scripts.ancien.
function Copy-Scripts([string]$Source, [string]$Programme) {
    $scripts = Get-DossierScripts $Programme
    $nouveau = "$scripts.nouveau"
    $ancien = "$scripts.ancien"
    if (Test-Path -LiteralPath $nouveau) { Remove-Item -LiteralPath $nouveau -Recurse -Force -ErrorAction Stop }
    Copy-Item -LiteralPath $Source -Destination $nouveau -Recurse -Force -ErrorAction Stop
    if (Test-Path -LiteralPath $scripts) {
        if (Test-Path -LiteralPath $ancien) { Remove-Item -LiteralPath $ancien -Recurse -Force -ErrorAction Stop }
        Move-Item -LiteralPath $scripts -Destination $ancien -ErrorAction Stop
    }
    Move-Item -LiteralPath $nouveau -Destination $scripts -ErrorAction Stop
}

# ---------------------------------------------------------------- Depot
# Le dossier InstallationPCData\scripts et les ressources (software, registre...) viennent du depot Git, verifie a chaque lancement. Pour passer a Forgejo, changer $UrlDepot
# et $GithubBranch : la suite marche avec toute archive zip qui contient InstallationPCData\scripts.
function Get-DossierDepot { Join-Path $script:DataDir 'depot' }

function Clear-Depot {
    $dossier = Get-DossierDepot
    if (Test-Path -LiteralPath $dossier) { Remove-Item -LiteralPath $dossier -Recurse -Force -ErrorAction Stop }
}

# Telecharge l'archive du depot sans figer la fenetre d'attente. $Etiquette (ETag) = version deja recue.
# Retourne l'etiquette de la nouvelle archive, ou $null si le depot n'a pas change : rien n'est telecharge.
function Save-ArchiveDepot([string]$Chemin, [string]$Etiquette) {
    $client = New-HttpClient 600
    $limite = New-Object System.Threading.CancellationTokenSource
    $reponse = $null
    try {
        $demande = New-Object System.Net.Http.HttpRequestMessage ([System.Net.Http.HttpMethod]::Get), $UrlDepot
        if ($Etiquette) { [void]$demande.Headers.TryAddWithoutValidation('If-None-Match', $Etiquette) }
        # 20 s pour joindre le depot, puis 10 min pour l'archive : elle peut contenir de gros installateurs
        $limite.CancelAfter(20000)
        $reponse = Wait-Task ($client.SendAsync($demande, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead, $limite.Token)) (T 'depot_attente')
        if ([int]$reponse.StatusCode -eq 304) { return $null }
        [void]$reponse.EnsureSuccessStatusCode()
        $recue = [string]$reponse.Headers.ETag
        # Forgejo n'envoie pas d'ETag pour une archive, mais un lien qui contient le commit : le fichier n'est pas lu si c'est le meme
        if (-not $recue -and $reponse.Headers.Contains('Link') -and ($reponse.Headers.GetValues('Link') -join ' ') -match '/archive/([0-9a-f]{40,64})\b') { $recue = $Matches[1] }
        if ($recue -and $recue -ceq $Etiquette) { return $null }
        $fichier = [System.IO.File]::Create($Chemin)
        try {
            $copie = $reponse.Content.CopyToAsync($fichier)
            $fin = [System.Threading.Tasks.Task]::WhenAny([System.Threading.Tasks.Task[]]@($copie, [System.Threading.Tasks.Task]::Delay(600000)))
            [void](Wait-Task $fin (T 'depot_attente'))
            if (-not $copie.IsCompleted) { throw (T 'depot_trop_long') }
            [void]$copie.GetAwaiter().GetResult()
        } finally { $fichier.Dispose() }
        return $recue
    } finally {
        if ($reponse) { $reponse.Dispose() }
        $limite.Dispose()
        $client.Dispose()
    }
}

# Telecharge et extrait le depot dans le dossier de donnees, protege en ecriture.
# Retourne sa racine et son etiquette, ou $null si le depot n'a pas change.
function Get-Depot([string]$Etiquette) {
    Clear-Depot
    $dossier = Get-DossierDepot
    [void][System.IO.Directory]::CreateDirectory($dossier)
    $archive = Join-Path $dossier 'depot.zip'
    $recue = Save-ArchiveDepot $archive $Etiquette
    if ($null -eq $recue) { return $null }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $contenu = Join-Path $dossier 'contenu'
    [System.IO.Compression.ZipFile]::ExtractToDirectory($archive, $contenu)
    # L'archive contient un seul dossier, du nom du depot
    foreach ($racine in @($contenu) + @(Get-ChildItem -LiteralPath $contenu -Directory | ForEach-Object { $_.FullName })) {
        if (Test-Path -LiteralPath (Join-Path (Get-DossierScripts $racine) '_commun.ps1')) { return @{ Racine = $racine; Etiquette = $recue } }
    }
    throw (T 'depot_sans_scripts')
}

# Ce qui a ete recu du depot la derniere fois : etiquette, empreinte de scripts, fichiers des ressources
function Get-CheminSuiviDepot { Join-Path $script:DataDir 'depot.json' }

function Read-SuiviDepot {
    $suivi = @{ Adresse = ''; Etiquette = ''; Scripts = ''; Programme = ''; Ressources = @{} }
    try {
        $lu = Read-Json (Get-CheminSuiviDepot)
        if ($lu) {
            foreach ($nom in 'Adresse', 'Etiquette', 'Scripts', 'Programme') { $suivi[$nom] = [string]$lu.$nom }
            if ($suivi.Adresse -ne $UrlDepot) { $suivi.Etiquette = '' }   # autre depot : tout redemander, mais garder les empreintes
            if ($lu.Ressources) { foreach ($p in $lu.Ressources.PSObject.Properties) { $suivi.Ressources[$p.Name] = [string]$p.Value } }
            else {   # avant la 1.9.0 : seul softwares etait suivi, les autres ressources n'ont pas ete copiees
                $suivi.Etiquette = ''
                if ($lu.Softwares) { foreach ($p in $lu.Softwares.PSObject.Properties) { $suivi.Ressources["software\$($p.Name)"] = [string]$p.Value } }
            }
        }
    } catch { }   # illisible : tout est telecharge de nouveau
    return $suivi
}

# Fichiers d'un dossier : chemin relatif et chemin complet
function Get-FichiersRelatifs([string]$Dossier) {
    if (-not (Test-Path -LiteralPath $Dossier)) { return }
    $racine = (Get-Item -LiteralPath $Dossier).FullName.TrimEnd('\', '/').Length + 1
    foreach ($fichier in (Get-ChildItem -LiteralPath $Dossier -Recurse -File -Force | Sort-Object FullName)) {
        @{ Nom = $fichier.FullName.Substring($racine); Chemin = $fichier.FullName }
    }
}

# Fichiers des ressources d'un dossier InstallationPCData. Ses fichiers directs (etat, configuration) sont ignores.
# Tout sous-dossier non reserve est une ressource : un nouveau dossier est pris en compte sans modifier le programme.
function Get-FichiersRessources([string]$Donnees) {
    # Geres par le programme : jamais lus sur le depot ni sur une cle
    $reserves = @('lang', 'themes', 'journaux', 'secrets', 'reponses', 'depot', 'compte-rendu', 'temp', 'scripts', 'scripts.nouveau', 'scripts.ancien')
    if (-not (Test-Path -LiteralPath $Donnees)) { return }
    foreach ($dossier in (Get-ChildItem -LiteralPath $Donnees -Directory | Where-Object { $reserves -notcontains $_.Name } | Sort-Object Name)) {
        foreach ($fichier in @(Get-FichiersRelatifs $dossier.FullName)) { @{ Nom = Join-Path $dossier.Name $fichier.Nom; Chemin = $fichier.Chemin } }
    }
}

# Avant la 1.9.0, les logiciels etaient dans softwares, a cote du programme : les deplacer dans InstallationPCData\software.
# Un fichier different des deux cotes reste dans l'ancien dossier.
function Move-AnciensSoftwares {
    $ancien = Join-Path (Get-DossierProgramme) 'softwares'
    if (-not (Test-Path -LiteralPath $ancien)) { return }
    foreach ($fichier in @(Get-FichiersRelatifs $ancien)) {
        $chemin = Join-Path (Join-Path $script:DataDir 'software') $fichier.Nom
        try {
            if (Test-Path -LiteralPath $chemin) {
                if ((Get-Sha256 $chemin) -eq (Get-Sha256 $fichier.Chemin)) { Remove-Item -LiteralPath $fichier.Chemin -Force -ErrorAction Stop }
                else { Write-Journal 'ATTENTION' (T 'log_softwares_reste' $fichier.Nom) }
                continue
            }
            [void][System.IO.Directory]::CreateDirectory((Split-Path -Parent $chemin))
            Move-Item -LiteralPath $fichier.Chemin -Destination $chemin -ErrorAction Stop
        } catch { Write-Journal 'ATTENTION' (T 'log_ressource_echec' "softwares\$($fichier.Nom)", $_.Exception.GetBaseException().Message) }
    }
    if (@(Get-FichiersRelatifs $ancien)) { return }
    try { Remove-Item -LiteralPath $ancien -Recurse -Force -ErrorAction Stop; Write-Journal 'INFO' (T 'log_softwares_deplace') } catch { }   # dossier ouvert ailleurs
}

# Met a jour les ressources depuis le depot. Un fichier ajoute ou modifie sur le PC n'est jamais efface ni remplace.
# $Connus = empreintes des fichiers venus du depot, mises a jour ici. Retourne $false si un fichier n'a pas pu etre copie.
function Update-Ressources([string]$Source, [string]$Cible, [hashtable]$Connus) {
    $complet = $true
    foreach ($fichier in @(Get-FichiersRessources $Source)) {
        $nom = $fichier.Nom
        $chemin = Join-Path $Cible $nom
        try {
            $nouvelle = Get-Sha256 $fichier.Chemin
            $signe = '+'
            if (Test-Path -LiteralPath $chemin) {
                $actuelle = Get-Sha256 $chemin
                if ($actuelle -eq $nouvelle) { $Connus[$nom] = $nouvelle; continue }
                if ($Connus[$nom] -ne $actuelle) { Write-Journal 'INFO' (T 'log_ressource_garde' $nom); continue }
                $signe = '*'
            }
            [void][System.IO.Directory]::CreateDirectory((Split-Path -Parent $chemin))
            Copy-Item -LiteralPath $fichier.Chemin -Destination $chemin -Force -ErrorAction Stop
            $Connus[$nom] = $nouvelle
            Write-Journal 'INFO' "  $signe $DataFolderName\$nom"
        } catch {
            $complet = $false
            Write-Journal 'ATTENTION' (T 'log_ressource_echec' $nom, $_.Exception.GetBaseException().Message)
        }
    }
    return $complet
}

# Empreinte d'un dossier : noms relatifs et contenus
function Get-Empreinte([string]$Dossier) {
    if (-not (Test-Path -LiteralPath $Dossier)) { return '' }
    $racine = (Get-Item -LiteralPath $Dossier).FullName.Length
    $lignes = foreach ($fichier in (Get-ChildItem -LiteralPath $Dossier -Recurse -File | Sort-Object FullName)) {
        '{0}|{1}' -f $fichier.FullName.Substring($racine), (Get-Sha256 $fichier.FullName)
    }
    return ($lignes -join "`n")
}

# Difference entre deux empreintes : fichiers ajoutes, modifies, retires
function Compare-Empreinte([string]$Avant, [string]$Apres) {
    $tables = foreach ($texte in @($Avant, $Apres)) {
        $table = @{}
        foreach ($ligne in ($texte -split "`n")) {
            if ($ligne) { $nom, $code = $ligne -split '\|', 2; $table[$nom.TrimStart('\', '/')] = $code }
        }
        $table
    }
    $ancien, $nouveau = $tables
    return @{
        Ajoutes  = @($nouveau.Keys | Where-Object { -not $ancien.ContainsKey($_) } | Sort-Object)
        Modifies = @($nouveau.Keys | Where-Object { $ancien.ContainsKey($_) -and $ancien[$_] -ne $nouveau[$_] } | Sort-Object)
        Retires  = @($ancien.Keys | Where-Object { -not $nouveau.ContainsKey($_) } | Sort-Object)
    }
}

# Une seule mise a jour a la fois : programme ouvert par un administrateur et tache systeme.
# Un fichier du dossier protege, et non un verrou nomme : un utilisateur ne peut pas le prendre.
function Lock-Depot([int]$Secondes) {
    $fin = (Get-Date).AddSeconds($Secondes)
    while ($true) {
        try { $script:VerrouDepot = [System.IO.File]::Open((Join-Path $script:DataDir 'depot.verrou'), 'OpenOrCreate', 'ReadWrite', 'None'); return $true }
        catch { if ((Get-Date) -ge $fin) { return $false } }
        Start-Sleep -Milliseconds 300
    }
}
function Unlock-Depot { if ($script:VerrouDepot) { $script:VerrouDepot.Dispose(); $script:VerrouDepot = $null } }

# Au lancement : recupere le dossier scripts et les ressources du depot s'ils manquent ou s'ils ont change, et dit ce qui a ete fait.
# Depot injoignable : les etapes deja presentes sont gardees.
function Sync-Depot {
    $programme = Get-DossierProgramme
    $scripts = Get-DossierScripts $programme
    try {
        $suivi = Read-SuiviDepot
        Move-AnciensSoftwares
        $avant = Get-Empreinte $scripts
        # Un dossier scripts touche sur le PC ou une ressource effacee : tout redemander
        $intact = $avant -and $avant -ceq $suivi.Scripts -and -not @($suivi.Ressources.Keys | Where-Object { -not (Test-Path -LiteralPath (Join-Path $script:DataDir $_)) })
        $depot = Get-Depot $(if ($intact) { $suivi.Etiquette } else { '' })
        if (-not $depot) { Write-Journal 'OK' (T 'log_depot_a_jour' $RepoUrl) }
        else {
            $source = Get-DossierScripts $depot.Racine
            $apres = Get-Empreinte $source
            $complet = $true
            if ($apres -ceq $avant) { Write-Journal 'OK' (T 'log_depot_a_jour' $RepoUrl) }
            elseif (-not (Lock-Machine)) { $complet = $false; Write-Journal 'ATTENTION' (T 'log_depot_occupe') }   # une autre session execute ces scripts
            else {
                try { Copy-Scripts $source $programme } finally { Unlock-Machine }
                $ecart = Compare-Empreinte $avant $apres
                Write-Journal 'OK' (T 'log_depot' $RepoUrl, $ecart.Ajoutes.Count, $ecart.Modifies.Count, $ecart.Retires.Count)
                if ($avant) {
                    foreach ($nom in $ecart.Ajoutes) { Write-Journal 'INFO' "  + $nom" }
                    foreach ($nom in $ecart.Modifies) { Write-Journal 'INFO' "  * $nom" }
                    foreach ($nom in $ecart.Retires) { Write-Journal 'INFO' "  - $nom" }
                }
            }
            if (-not (Update-Ressources (Join-Path $depot.Racine $DataFolderName) $script:DataDir $suivi.Ressources)) { $complet = $false }
            $copie = Join-Path $depot.Racine ([System.IO.Path]::GetFileName($SelfPath))
            $suivi.Programme = if (Test-Path -LiteralPath $copie) { Get-Sha256 $copie } else { '' }
            $suivi.Adresse = $UrlDepot
            $suivi.Scripts = $apres
            $suivi.Etiquette = if ($complet) { $depot.Etiquette } else { '' }   # incomplet : reessayer au prochain lancement
            Write-TextFile (Get-CheminSuiviDepot) ($suivi | ConvertTo-Json)
        }
        if ($suivi.Programme -and $suivi.Programme -ne (Get-Sha256 $SelfPath)) { Write-Journal 'ATTENTION' (T 'log_depot_version' $RepoUrl) }
    } catch {
        $message = $_.Exception.GetBaseException().Message
        if (Test-Path -LiteralPath $scripts) { Write-Journal 'ATTENTION' (T 'log_depot_absent' $RepoUrl, $message) }
        else {
            Write-Journal 'ERREUR' (T 'depot_requis' $RepoUrl, $message)
            [void](Show-Msg (T 'depot_requis' $RepoUrl, $message) -Warn)
        }
    }
    try { Clear-Depot } catch { }   # sera efface au prochain lancement
}

# Copie les ressources posees a cote du fichier lance. Celles deja identiques sur le PC ne sont pas recopiees.
function Copy-Ressources($Fichiers, [string]$Cible) {
    foreach ($fichier in $Fichiers) {   # $null : rien a copier
        $chemin = Join-Path $Cible $fichier.Nom
        $origine = Get-Item -LiteralPath $fichier.Chemin -Force
        if (Test-Path -LiteralPath $chemin) {
            $present = Get-Item -LiteralPath $chemin -Force
            # 2 s : precision des dates sur une cle en FAT
            if ($present.Length -eq $origine.Length -and [Math]::Abs(($present.LastWriteTimeUtc - $origine.LastWriteTimeUtc).TotalSeconds) -le 2) { continue }
        }
        [void][System.IO.Directory]::CreateDirectory((Split-Path -Parent $chemin))
        if ($origine.Length -lt 10MB) { Copy-Item -LiteralPath $fichier.Chemin -Destination $chemin -Force -ErrorAction Stop; continue }
        # Gros fichier : fenetre d'attente
        $lecture = [System.IO.File]::OpenRead($fichier.Chemin)
        try {
            $ecriture = [System.IO.File]::Create($chemin)
            try { [void](Wait-Task ($lecture.CopyToAsync($ecriture, 1MB)) (T 'ressource_copie' ([System.IO.Path]::GetFileName($chemin)))) }
            finally { $ecriture.Dispose() }
        } finally { $lecture.Dispose() }
        [System.IO.File]::SetLastWriteTimeUtc($chemin, $origine.LastWriteTimeUtc)
    }
}

# Le fichier lance peut-il etre supprime une fois le programme installe ? Seulement un fichier seul, sur un disque interne.
# Gardes : cle ou disque USB, partage reseau, et copie preparee (scripts ou ressources a cote).
function Test-SourceEffacable {
    $dossier = Get-DossierProgramme
    if ((Test-Path -LiteralPath (Get-DossierScripts $dossier)) -or (Test-Path -LiteralPath (Join-Path $dossier 'softwares'))) { return $false }
    if (@(Get-FichiersRessources (Join-Path $dossier $DataFolderName))) { return $false }
    try {
        return (Get-TypeDisque ([System.IO.Path]::GetPathRoot($SelfPath))) -eq 'interne'
    } catch { return $false }   # dans le doute, garder
}

# Copie le programme et ses scripts dans le dossier choisi. L'avancement deja present est garde.
# $DejaConfigure : PC deja en service, aucune phase a faire
function Install-Paquet([string]$Dossier, [switch]$DejaConfigure) {
    $source = Get-DossierProgramme
    [void][System.IO.Directory]::CreateDirectory($Dossier)
    Protect-Programme $Dossier -Toujours
    $cible = Join-Path $Dossier ($AppName + [System.IO.Path]::GetExtension($SelfPath))
    Copy-Item -LiteralPath $SelfPath -Destination $cible -Force -ErrorAction Stop
    if ((Get-Sha256 $cible) -ne (Get-Sha256 $SelfPath)) { throw (T 'upd_bad_hash') }

    $scripts = Get-DossierScripts $source   # absent si le programme est lance seul : il viendra du depot
    if (Test-Path -LiteralPath $scripts) { Copy-Scripts $scripts $Dossier }
    $donnees = Join-Path $Dossier $DataFolderName
    Copy-Ressources (Get-FichiersRelatifs (Join-Path $source 'softwares')) (Join-Path $donnees 'software')   # ancien nom, avant la 1.9.0
    Copy-Ressources (Get-FichiersRessources (Join-Path $source $DataFolderName)) $donnees
    $reglages = Join-Path $source 'reglages.json'   # facultatif, jamais sur le depot : lu par les etapes
    if (Test-Path -LiteralPath $reglages) { Copy-Item -LiteralPath $reglages -Destination $Dossier -Force -ErrorAction Stop }
    # Le poste est deja protege, et la confirmation deja donnee
    $etat = Join-Path $donnees 'etat.json'
    if (-not (Test-Prepare $Dossier)) {
        $nouveau = New-EtatMachine
        $nouveau.Securise = $true
        if ($DejaConfigure) { $nouveau.Phase = 4; $nouveau.Termine = $true }
        Write-Etat $etat $nouveau
    }
    # Le programme installe supprime ce fichier a son demarrage, s'il n'a pas change (voir Start-Cleanup)
    if (-not $DejaConfigure -and (Test-SourceEffacable)) {
        $info = @{ Path = $SelfPath; Hash = (Get-Sha256 $SelfPath) }
        Write-TextFile (Join-Path (Split-Path -Parent $etat) 'cleanup.json') ($info | ConvertTo-Json)
    }
    Save-DossierInstalle $Dossier   # en dernier : une copie interrompue sera a refaire
    return $cible
}

# Dossier du Planificateur de taches, modifiable seulement par le systeme et les administrateurs
function Initialize-DossierTaches {
    $service = New-Object -ComObject Schedule.Service
    $service.Connect()
    try { $dossier = $service.GetFolder($DossierTaches) } catch { $dossier = $service.GetFolder('\').CreateFolder($DossierTaches.TrimStart('\')) }
    $dossier.SetSecurityDescriptor('O:BAG:BAD:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;;FRFX;;;AU)', 0)
}

# $Droits (SDDL) : qui peut lire, demarrer ou modifier la tache
function Register-TacheProgramme([string]$Nom, [string]$Option, [hashtable]$Reglages, [string]$Droits) {
    if ($IsExe) { $action = New-ScheduledTaskAction -Execute $SelfPath -Argument $Option }
    else { $action = New-ScheduledTaskAction -Execute $PowerShellExe -Argument "$(Get-ScriptArguments $SelfPath) $Option" }
    $null = Register-ScheduledTask -TaskPath $DossierTaches -TaskName $Nom -Action $action @Reglages -Force -ErrorAction Stop
    $service = New-Object -ComObject Schedule.Service
    $service.Connect()
    $service.GetFolder($DossierTaches).GetTask($Nom).SetSecurityDescriptor($Droits, 0)
}

# Un utilisateur peut demarrer cette tache, mais ni la modifier, ni lui passer quoi que ce soit : elle n'utilise aucun parametre
function Register-TacheMaj {
    $reglages = @{
        Description = T 'tache_maj'
        Principal   = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
        Settings    = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::FromMinutes(30)) -MultipleInstances IgnoreNew -Priority 5
    }
    Register-TacheProgramme $NomTacheMaj '-MiseAJour' $reglages 'O:BAG:BAD:P(A;;FA;;;SY)(A;;FA;;;BA)(A;;FRFX;;;AU)'
}

# Tache planifiee : relance l'application quand un administrateur ouvre une session, avec ses droits complets
function Register-Tache {
    $params = @{
        Description = T 'tache_reprise'
        Trigger   = New-ScheduledTaskTrigger -AtLogOn
        Principal = New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-544' -RunLevel Highest
        Settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances Parallel -Priority 5
    }
    Register-TacheProgramme $NomTache '-OuvertureSession' $params 'O:BAG:BAD:P(A;;FA;;;SY)(A;;FA;;;BA)'
}

# Une config ecrite par une ancienne version garde ses valeurs : y appliquer une fois ce qui a change
#   1 : nouveaux reglages par defaut
#   2 : langues et themes copies sans avoir ete choisis
function Update-Reglages {
    $json = $null
    try { $json = Read-Json $script:ConfigPath } catch { }   # illisible : les defauts servent deja
    $faite = 0
    if ($json -and $json.PSObject.Properties['VersionReglages']) { $faite = [int]$json.VersionReglages }
    if ($faite -ge $VersionReglages) { return }
    if ($faite -lt 1) { foreach ($cle in @('MinToTray', 'StartMenuShortcut', 'CheckUpdates')) { $script:Cfg[$cle] = $true } }
    if ($faite -lt 2) {
        Remove-RessourceInutile 'lang' 'en' $script:Cfg.Lang
        Remove-RessourceInutile 'themes' 'light' $script:Cfg.Theme
    }
    if ($faite -lt 3 -and $script:Cfg.SonnerieFichier -eq 'Ring08.wav') { $script:Cfg.SonnerieFichier = 'Ring06.wav' }   # ancien son par defaut
    $script:Cfg.VersionReglages = $VersionReglages
    Save-Config
}

# Retire un fichier de langue ou de theme, sauf s'il est utilise ou modifie a la main
function Remove-RessourceInutile([string]$Dossier, [string]$Code, [string]$Choisi) {
    $fichier = Get-ResourcePath $Dossier $Code
    $base = Get-ResourcePath $Dossier $Code -Base
    if ($Code -eq $Choisi -or -not (Test-Path -LiteralPath $fichier) -or -not (Test-Path -LiteralPath $base)) { return }
    if ((Get-Sha256 $fichier) -ne (Get-Sha256 $base)) { return }
    Remove-Item -LiteralPath $fichier, $base -Force -ErrorAction SilentlyContinue
}

# Prepare le poste une seule fois : langues, themes, configuration, droits, tache planifiee
function Initialize-Poste {
    $script:CanSave = $true
    Initialize-DataFiles
    if (-not (Test-Path -LiteralPath $script:ConfigPath)) {
        # Remplace la fenetre "premier lancement" de la template : rien a choisir sur un poste a preparer
        Import-Resources
        Import-Config
        Set-Theme
        Save-Config
        Import-RemoteList
        $script:Remote.SyncedVersion = $Version
        Save-RemoteList
    }
    Update-Reglages
    # Liste des langues et themes a proposer dans les Parametres ; la template les telecharge quand on les choisit
    Import-RemoteList
    if ($script:Remote.lang.Count -eq 0 -or $script:Remote.themes.Count -eq 0) {
        [void](Update-RemoteList)
        Save-RemoteList
    }
    if ($script:ErreurEtat) { return }
    if (-not $script:Etat.Securise) {
        Protect-Programme (Get-DossierProgramme) -Toujours
        $script:Etat.Securise = $true
        Write-Etat (Get-CheminEtat) $script:Etat
    }
    Protect-Programme (Get-DossierProgramme)   # corrige une protection incomplete, laissee par une version avant la 1.14.0
    if (Lock-Depot 20) { try { Sync-Depot } finally { Unlock-Depot } }
    else { Write-Journal 'ATTENTION' (T 'log_maj_occupee') }
    if ([int]$script:Etat.Phase -eq 4 -or $script:Etat.Abandonne) { Clear-Identifiants }
    Update-Raccourcis   # apres le depot, qui apporte l'icone du mode utilisateur
    Update-AccesPoste
    Register-TacheMaj
}

# Une seule fenetre par session. L'attente couvre un redemarrage de l'application.
function Lock-Session {
    try {
        $script:Mutex = New-Object System.Threading.Mutex($false, $VerrouSession)
        try { return $script:Mutex.WaitOne(8000) } catch [System.Threading.AbandonedMutexException] { return $true }
    } catch { return $false }
}

# Depot interne dont ce PC ne connait pas l'autorite (certificat du domaine, PC pas encore dedans) : propose de telecharger quand meme.
# L'exception vaut pour ce serveur, ce certificat et cette ouverture du programme. Jamais dans les modes sans fenetre, qui ne passent pas ici.
function Confirm-CertificatDepot {
    if (-not ('CertificatDepot' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Net;
using System.Net.Security;
using System.Security.Cryptography.X509Certificates;
public static class CertificatDepot {
    static string serveur, accepte;
    public static volatile string Refuse;   // empreinte du certificat refuse, si seule son autorite est inconnue
    public static void Surveiller(string adresse) {
        serveur = new Uri(adresse).Authority; accepte = null; Refuse = null;
        ServicePointManager.ServerCertificateValidationCallback = Verifier;
    }
    public static void Accepter() { accepte = Refuse; }
    static bool Verifier(object demande, X509Certificate certificat, X509Chain chaine, SslPolicyErrors erreurs) {
        if (erreurs == SslPolicyErrors.None) return true;
        HttpWebRequest web = demande as HttpWebRequest;
        // Mauvais nom de serveur, ou autre serveur : toujours refuse
        if (web == null || web.Address.Authority != serveur || erreurs != SslPolicyErrors.RemoteCertificateChainErrors) return false;
        foreach (X509ChainStatus etat in chaine.ChainStatus)
            if (etat.Status != X509ChainStatusFlags.UntrustedRoot && etat.Status != X509ChainStatusFlags.PartialChain
                && etat.Status != X509ChainStatusFlags.RevocationStatusUnknown && etat.Status != X509ChainStatusFlags.OfflineRevocation) return false;
        string empreinte = new X509Certificate2(certificat).Thumbprint;
        if (accepte != null && empreinte == accepte) return true;
        Refuse = empreinte;
        return false;
    }
}
'@
    }
    [CertificatDepot]::Surveiller($RepoUrl)
    $client = New-HttpClient 15
    try { (Wait-Task ($client.GetAsync($RepoUrl, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead)) (T 'depot_attente')).Dispose() }
    catch { }   # depot injoignable : Sync-Depot le dira
    finally { $client.Dispose() }
    if (-not [CertificatDepot]::Refuse) { return }
    $serveur = ([Uri]$RepoUrl).Host
    if (Show-Msg (T 'certificat_question' $serveur) -YesNo -Warn) {
        [CertificatDepot]::Accepter()
        Write-Journal 'ATTENTION' (T 'log_certificat_accepte' $serveur, $script:Session.Nom, ([CertificatDepot]::Refuse))
    } else { Write-Journal 'ATTENTION' (T 'log_certificat_refuse' $serveur) }
}

# Verifications faites avant le framework. Retourne $true si la fenetre doit s'ouvrir.
function Initialize-Application {
    $script:OuvertureSession = [Environment]::GetCommandLineArgs() -contains '-OuvertureSession'
    $script:Session = Get-InfoSession
    $script:MainForm = $null
    $script:NeedRestore = [bool]$Relaunched -and -not $IsExe   # premiere fenetre visible malgre la console cachee
    $script:CanSave = $false
    Set-DataDir (Get-DossierProgramme)
    Import-Resources
    Import-Config
    Set-Theme
    Import-Icons
    Import-Etat
    if ($IsIse) { return $true }   # mode developpement : rien n'est installe
    if ($script:OuvertureSession -and ($script:Etat.Termine -or $script:Etat.Abandonne)) { return $false }

    # Session d'un utilisateur simple : Windows demande le compte d'un administrateur
    if (-not $script:Session.Eleve -and ($script:Session.MembreAdmin -or -not $script:OuvertureSession)) {
        # Un lecteur reseau n'est pas visible depuis la session elevee
        $racine = [System.IO.Path]::GetPathRoot($SelfPath)
        if ($racine.StartsWith('\\') -or ([System.IO.DriveInfo]$racine).DriveType -eq 'Network') { [void](Show-Msg (T 'copier_local') -Warn); return $false }
        if (Start-Eleve) { $script:FenetreVue = $true; return $false }   # la copie elevee prend la suite
    }
    if (-not $script:Session.Eleve) { [void](Show-Msg (T 'droits_requis') -Warn); return $false }
    # Premiere fois sur ce poste : ne rien modifier sans accord
    $dossier = Get-DossierInstalle
    if (-not $dossier) {
        $dossier = Show-PremiereInstallation
        if (-not $dossier) { return $false }
        if ($dossier -eq (Get-DossierProgramme)) {   # deja au bon endroit : Initialize-Poste fait le reste
            try { Save-DossierInstalle $dossier }
            catch { [void](Show-Msg (T 'install_failed' $_.Exception.Message) -Warn); return $false }
        }
    }
    if ($dossier -ne (Get-DossierProgramme)) {
        try { Start-App -Path (Install-Paquet $dossier) }
        catch { [void](Show-Msg (T 'install_failed' $_.Exception.Message) -Warn) }
        return $false
    }
    if (-not (Lock-Session)) {
        if (-not $script:OuvertureSession) { [void](Show-Msg (T 'deja_en_cours') -Warn) }
        return $false
    }
    # Reprise automatique apres un redemarrage : personne pour repondre, les etapes deja recues suffisent
    if (-not $script:OuvertureSession -or -not (Test-Path -LiteralPath (Get-DossierScripts (Get-DossierProgramme)))) {
        try { Confirm-CertificatDepot } catch { Write-Journal 'ATTENTION' (T 'action_failed' $_.Exception.GetBaseException().Message) }
    }
    try { Initialize-Poste } catch {
        Write-Journal 'ERREUR' (T 'action_failed' $_.Exception.Message)
        [void](Show-Msg (T 'poste_echec' $_.Exception.Message) -Warn)
    }
    return $true
}

# Une mise a jour proposee au demarrage passe avant : elle relance le programme et couperait une etape
function Start-LancementLibre {
    $fenetres = @([System.Windows.Forms.Application]::OpenForms | Where-Object { $_.Modal })
    if ($script:Check -or $fenetres.Count -gt 0) { Start-Delayed 500 { Start-LancementLibre }; return }
    Start-Lancement
}

# Au lancement : demande les identifiants s'ils manquent, puis reprend si besoin
function Start-Lancement {
    $phase = [int]$script:Etat.Phase
    # Apres un abandon : proposer tout de suite de reprendre
    if ($script:Etat.Abandonne -and -not $script:Etat.Termine -and -not $script:ErreurEtat -and $script:Session.Eleve -and (Test-Avancement)) { Start-Execution; return }
    if ($phase -ne 4 -and -not $script:ErreurEtat -and -not $script:Etat.Abandonne -and $script:Session.Eleve -and (Test-SessionPhase $phase $script:Session) -and
        (Get-EtapeSuivante $phase) -and (Test-IdentifiantsManquants $phase)) {
        [void](Confirm-Identifiants $phase)   # puis attendre un clic, meme a l'ouverture de session
        return
    }
    Start-RepriseAuto
}

# Reprise automatique d'une phase deja commencee, apres un redemarrage ou une nouvelle ouverture de session
function Start-RepriseAuto {
    if (-not $script:OuvertureSession -or -not $script:Cfg.RepriseAuto -or $script:Etat.Termine -or $script:Etat.Abandonne -or $script:Etat.Suspendue) { return }
    $phase = [int]$script:Etat.Phase
    $controle = $phase -eq 4 -and (Test-PhaseSautee 4) -and $script:Etat.Sessions.Count -gt 0   # controle final apres la derniere phase
    if (-not $script:Etat.Sessions.Contains("$phase") -and -not $controle) { return }   # phase pas encore commencee : attendre le clic sur Demarrer
    $etape = Get-EtapeSuivante $phase
    if (-not $etape -or (Get-Fiche $phase $etape.Id).Statut -eq 'erreur') { return }   # erreur : decision humaine
    Start-Execution -Auto
}

# ---------------------------------------------------------------- Fenetre principale
function New-MainWindow {
    $form = New-BaseForm $AppName 1000 644
    $ui = @{ Form = $form; Tuiles = @(); CasesPhase = @() }
    [void](New-Label $form (T 'app_title') 16 8 780 32 -Title)
    $script:BulleSon = New-Object System.Windows.Forms.ToolTip
    $script:CurseurSon = New-CurseurSon $form 832 10
    $script:BulleSon.SetToolTip($script:CurseurSon, (T 'son_volume' (Get-VolumeSonnerie)))
    $script:BoutonSon = New-Btn $form '' 948 10 36 30 { Switch-Sonnerie }
    Update-BoutonSon
    Register-ClicBloque $form $script:BoutonSon $script:CurseurSon
    $droits = T 'no'
    if ($script:Session.Eleve) { $droits = T 'yes' }
    $texte = T 'info_session' $env:COMPUTERNAME, $script:Session.Nom, $droits, $Version
    [void](New-Label $form $texte 16 42 968 -Muted)

    $x = 16
    foreach ($p in $Phases) {
        $tuile = New-Btn $form '' $x 70 236 50 { $script:PhaseVue = [int]$this.Tag; Update-Affichage }
        $tuile.Tag = $p.Id
        $ui.Tuiles += $tuile
        # Posee sur le bouton : cliquer la case ne change pas la phase affichee. Le programme la coche lui-meme.
        $case = New-Check $tuile '' 10 14 18 $true
        $case.Height = S 22
        $case.AutoCheck = $false
        $case.Tag = $p.Id
        $case.AccessibleName = T 'phase' $p.Id
        $case.Add_Click({ Set-PhaseCochee ([int]$this.Tag) (-not $this.Checked) })
        $ui.CasesPhase += $case
        $x += 244
    }
    $ui.Consigne = New-Label $form '' 16 128 968 24

    $liste = New-Object System.Windows.Forms.ListView
    $liste.View = 'Details'
    $liste.HeaderStyle = 'None'
    $liste.FullRowSelect = $true
    $liste.MultiSelect = $false
    $liste.HideSelection = $false
    $liste.ShowItemToolTips = $true
    $liste.BorderStyle = 'FixedSingle'
    $liste.BackColor = $script:Pal.Panel
    $liste.ForeColor = $script:Pal.Text
    $liste.CheckBoxes = $true
    foreach ($largeur in @(150, 184, 66)) { [void]$liste.Columns.Add('', (S $largeur)) }
    $liste.Add_SelectedIndexChanged({ Update-BoutonsEtape })
    # Un double-clic ouvre le journal : il ne doit pas changer aussi la case
    # Windows signale aussi les cases quand il cree la liste : seul un clic ou une touche compte
    $script:CaseHumaine = $false
    $liste.Add_MouseDown({ $script:DoubleClic = $_.Clicks -gt 1; $script:CaseHumaine = $true })
    $liste.Add_ItemCheck({ if ($script:DoubleClic -and -not $script:RemplissageListe) { $_.NewValue = $_.CurrentValue } })
    $liste.Add_KeyDown({ $script:DoubleClic = $false; $script:CaseHumaine = $true })
    $liste.Add_ItemChecked({
        if ($script:RemplissageListe -or -not $script:CaseHumaine -or -not $this.Visible -or -not $script:Ui) { return }
        $id = $_.Item.Name
        if ((Test-Decochee $script:PhaseVue $_.Item.Tag) -ne $_.Item.Checked) { return }   # deja a jour
        Set-EtapeCochee $script:PhaseVue $id $_.Item.Checked
        Start-Delayed 50 { Update-Affichage }   # pas ici : la liste est en train de changer
    })
    $liste.Add_DoubleClick({ Open-JournalSelection })
    $ui.Liste = Add-Control $form $liste 16 158 420 394

    $console = New-Object System.Windows.Forms.RichTextBox
    $console.ReadOnly = $true
    $console.BorderStyle = 'FixedSingle'
    $console.BackColor = $script:Pal.Panel
    $console.ForeColor = $script:Pal.Text
    $console.DetectUrls = $false
    $console.HideSelection = $false
    $ui.Console = Add-Control $form $console 444 158 540 394

    $fond = New-Zone $form 16 560 968 8
    $fond.BackColor = $script:Pal.Control
    $ui.Barre = New-Zone $fond 0 0 0 8
    $ui.Barre.BackColor = $script:Pal.Accent
    $ui.Avancement = New-Label $form '' 16 572 968 -Muted

    $ui.Demarrer = New-Btn $form (T 'demarrer') 16 600 140 32 { Start-Execution } -Primary
    $ui.Pause = New-Btn $form (T 'pause') 164 600 90 32 {
        if ($script:Execution) { $script:Execution.Pause = $true; Update-Affichage }
    }
    $ui.Arreter = New-Btn $form (T 'arreter') 262 600 90 32 {
        if ($script:Execution -and (Show-Msg (T 'arreter_confirmer') -YesNo -Warn) -and $script:Execution) {
            $script:Execution.RelanceDirecte = $false
            Stop-ProcessusEtape 'stop'
        }
    }
    $ui.Relancer = New-Btn $form (T 'relancer') 376 600 130 32 {
        if ($script:Ui.Liste.SelectedItems.Count -gt 0) { Invoke-Relance $script:PhaseVue $script:Ui.Liste.SelectedItems[0].Name }
    }
    $ui.Forcer = New-Btn $form (T 'forcer') 514 600 124 32 {
        if ($script:Ui.Liste.SelectedItems.Count -gt 0) { Invoke-Forcage $script:PhaseVue $script:Ui.Liste.SelectedItems[0].Name }
    }
    $ui.Journaux = New-Btn $form (T 'journaux') 646 600 96 32 { Open-JournalSelection }
    $abandon = New-Btn $form (T 'abandonner') 750 600 116 32 { Invoke-Abandon }
    $abandon.ForeColor = $script:Pal.Warning
    $abandon.FlatAppearance.BorderColor = $script:Pal.Warning
    [void](New-Btn $form (T 'settings') 874 600 110 32 { Show-Settings })

    $form.Add_FormClosing({
        $evenement = $_
        if ($script:Reopen -or -not $script:Execution) { return }
        if ($evenement.CloseReason -eq 'WindowsShutDown') { return }   # l'etape sera reprise au prochain demarrage
        if (-not (Show-Msg (T 'fermer_confirmer') -YesNo -Warn)) { $evenement.Cancel = $true; return }
        Stop-ProcessusEtape 'stop'
        $run = $script:Execution
        if ($run -and $run.Etape -and $run.Proc -and -not $run.EnQuestion) {   # Proc vide : l'etape est finie, on attendait un choix
            try { (Get-Fiche $run.Phase $run.Etape.Id).Statut = 'interrompue'; Save-Etat } catch { }
            Write-Journal 'ATTENTION' (T 'msg_interrompue') $run.Etape.Id
        }
        $script:Execution = $null
        Unlock-Machine
    })

    $script:Ui = $ui
    if ($Utilisateur) { Set-FenetreUtilisateur $form }
    if (-not $script:Minuteur) {   # une seule fois : la fenetre est recreee au changement de langue ou de theme
        Import-FinJournal
        $script:Minuteur = Register-AppTimer 200 1000 {
            try { Update-Execution } catch { Stop-SurErreur $_.Exception.Message }
        }
        Reset-Son
        [void](Register-AppTimer 250 250 { Update-Sonnerie })
        # Tant que le programme est ouvert : ni veille, ni ecran eteint, ni ecran de veille, donc pas de verrouillage.
        # Aucune touche n'est simulee : la sonnerie compte toujours les secondes sans souris ni clavier.
        if (-not $Utilisateur) { try { [Eveil]::Garder() } catch { } }
        Start-Delayed 1500 { Start-LancementLibre }
    }
    Show-Console
    Update-Affichage
    return $form
}

# ######################################################################
#                            MODE UTILISATEUR
#  Lance avec -Utilisateur : "Configurer mon poste", pour la session ouverte.
#  Meme moteur, avec une seule phase (5) dont les etapes sont dans InstallationPCData\scripts\utilisateur.
#  Aucun droit administrateur : l'avancement, les reponses et les journaux vont dans
#  %LOCALAPPDATA%\InstallationPC. Le dossier du programme est seulement lu.
#  Ce bloc remplace les fonctions qui touchent au poste : les 4 phases ne passent jamais ici.
# ######################################################################
if ($Utilisateur) {
    $Phases = @(@{ Id = 5; Session = 'utilisateur'; Identifiants = @() })
    $NomsIdentifiants = @()
    $VerrouMoteur  = 'Local\InstallationPC-Utilisateur-Moteur'
    $VerrouSession = 'Local\InstallationPC-Utilisateur'
    foreach ($cle in @('StartMenuShortcut', 'MinToTray', 'CheckUpdates', 'RepriseAuto', 'Sonnerie')) { $DefaultOptions[$cle] = $false }

    function Set-DataDir([string]$ProgramDir) {
        $script:DataDir     = Join-Path (Join-Path $env:LOCALAPPDATA 'InstallationPC') $DataFolderName
        $script:ConfigPath  = Join-Path $script:DataDir 'config.json'
        $script:IconPath    = Join-Path $script:DataDir 'utilisateur.ico'
        $script:CleanupPath = Join-Path $script:DataDir 'cleanup.json'
        $script:RemotePath  = Join-Path $script:DataDir 'remote.json'
    }

    # Compte coche dans le reset d'InstallationPC (Set-ResetComptes) : il efface lui-meme son avancement, a l'ouverture suivante.
    # Un administrateur ne doit pas effacer dans le profil d'un autre : un lien pose par l'utilisateur pourrait viser un autre dossier.
    function Clear-AncienPoste {
        $reset = [string](Get-ItemProperty -LiteralPath "HKLM:\$CleRegistre\$CleResets" -ErrorAction SilentlyContinue).($script:Session.Sid)
        if (-not $reset) { return }
        $marque = Join-Path $script:DataDir 'reset.txt'
        if ((Test-Path -LiteralPath $marque) -and [System.IO.File]::ReadAllText($marque) -eq $reset) { return }
        if (Test-Path -LiteralPath $script:DataDir) { Remove-Item -LiteralPath $script:DataDir -Recurse -Force -ErrorAction Stop }
        [void][System.IO.Directory]::CreateDirectory($script:DataDir)
        Write-TextFile $marque $reset
    }

    # Un texte "cle_utilisateur" passe avant le texte habituel, qui parle de phases
    function T([string]$Key, [object[]]$Values) {
        $text = $script:Strings["$($Key)_utilisateur"]
        if ($null -eq $text) { $text = $script:Strings[$Key] }
        if ($null -eq $text) { return $Key }
        if ($Values) { try { return ($text -f $Values) } catch { return $text } }
        return $text
    }

    # Icone propre a ce mode ; sans le fichier, celle du programme
    function Import-Icons {
        $script:IconWarnings.Clear()
        $script:AppIconBytes = $null
        $fichier = Join-Path (Join-Path (Get-DossierProgramme) $DataFolderName) 'icones\utilisateur.ico'
        try {
            $script:AppIcon = New-Object System.Drawing.Icon($fichier, [System.Windows.Forms.SystemInformation]::IconSize)
            $script:TrayIcon = New-Object System.Drawing.Icon($fichier, [System.Windows.Forms.SystemInformation]::SmallIconSize)
        } catch {
            $script:AppIcon = (ConvertFrom-IconBase64 $AppIconBase64 'InstallationPC' ([System.Windows.Forms.SystemInformation]::IconSize)).Icon
            $script:TrayIcon = $script:AppIcon
        }
    }

    # Pendant une etape, ce fichier ouvert empeche la mise a jour de remplacer le dossier scripts, meme depuis une autre session
    $VerrouillerMoteur = ${function:Lock-Machine}
    $LibererMoteur = ${function:Unlock-Machine}
    function Lock-Machine {
        if (-not (& $VerrouillerMoteur)) { return $false }
        try { $script:ScriptsOuverts = [System.IO.File]::Open((Join-Path (Get-DossierScripts) '_commun.ps1'), 'Open', 'Read', 'Read') } catch { }
        return $true
    }
    function Unlock-Machine {
        if ($script:ScriptsOuverts) { $script:ScriptsOuverts.Dispose(); $script:ScriptsOuverts = $null }
        & $LibererMoteur
    }

    # Societe de l'utilisateur, choisie au premier ecran. Les etapes la lisent avec Get-Valeur 'Societe'.
    # Liste : reglages.json, rubrique Societes, celui du PC puis celui du depot.
    function Get-Societes {
        foreach ($dossier in @((Get-DossierProgramme), (Get-DossierScripts))) {
            try {
                $rubrique = (Read-Json (Join-Path $dossier 'reglages.json')).Societes
                if ($rubrique) { return @($rubrique.Liste | Where-Object { $_.Nom }) }
            } catch { }   # absent, ou illisible : les etapes le signaleront
        }
    }
    function Import-Valeurs {
        $valeurs = [ordered]@{}
        $fichier = Join-Path $script:DataDir 'valeurs.json'
        if (Test-Path -LiteralPath $fichier) { foreach ($valeur in (Read-Json $fichier).PSObject.Properties) { $valeurs[$valeur.Name] = $valeur.Value } }
        return $valeurs
    }
    function Export-Valeurs($Valeurs) { Write-TextFile (Join-Path $script:DataDir 'valeurs.json') ($Valeurs | ConvertTo-Json -Depth 4) }

    # Demarre la tache systeme de mise a jour et l'attend, 30 s au plus. Hors ligne ou sans la tache : continuer avec la version presente.
    # Retourne $true si le programme lui-meme a change.
    function Update-DepuisUtilisateur {
        if (-not [System.Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()) { return $false }
        try {
            $empreinte = Get-Sha256 $SelfPath
            $service = New-Object -ComObject Schedule.Service
            $service.Connect()
            $bilan = Join-Path (Join-Path (Get-DossierProgramme) $DataFolderName) 'maj.json'
            $script:Maj = @{ Dossier = $service.GetFolder($DossierTaches); Bilan = $bilan; Avant = [System.IO.File]::GetLastWriteTimeUtc($bilan); Debut = Get-Date }
            [void]$script:Maj.Dossier.GetTask($NomTacheMaj).Run($null)
            $form = New-BaseForm $AppName 400 80
            $form.ControlBox = $false
            [void](New-Label $form (T 'maj_recherche') 16 28 368)
            $timer = New-Object System.Windows.Forms.Timer
            $timer.Interval = 300
            $timer.Tag = $form
            $timer.Add_Tick({
                $duree = ((Get-Date) - $script:Maj.Debut).TotalSeconds
                $finie = [System.IO.File]::GetLastWriteTimeUtc($script:Maj.Bilan) -ne $script:Maj.Avant
                if (-not $finie -and $duree -gt 3) { try { $finie = @(2, 4) -notcontains $script:Maj.Dossier.GetTask($NomTacheMaj).State } catch { $finie = $true } }   # 2 : en attente, 4 : en cours
                if ($finie -or $duree -gt 30) { $this.Stop(); $this.Tag.Close() }
            })
            $timer.Start()
            Show-Dialog $form
            $timer.Dispose()
            $form.Dispose()
            return (Get-Sha256 $SelfPath) -ne $empreinte
        } catch { return $false }
    }

    function Get-DossierEtapes([int]$Phase) { Join-Path (Get-DossierScripts) 'utilisateur' }
    function New-EtatMachine {
        [ordered]@{ Version = $Version; Phase = 5; Termine = $false; Abandonne = $false; Suspendue = $false; Sessions = [ordered]@{}; Sautees = [ordered]@{}; Etapes = [ordered]@{} }
    }
    function Test-SessionPhase([int]$Phase, $Session) { return $true }
    function Test-IdentifiantsManquants([int]$Phase) { return $false }
    function Confirm-Identifiants([int]$Phase) { return $true }
    function Get-EtapesDecochees([int]$Phase) { }        # une etape decochee n'est pas a faire
    function Test-RedemarrageRequis { return $false }    # rien ici ne redemarre le PC
    function Set-RedemarrageRequis { }
    function Update-AccesPoste { }
    function Update-Integration([string]$Program, [switch]$RemoveDisabled) { }
    function Start-Lancement { }                         # attendre un clic sur Demarrer

    # Jamais "Termine" : une etape ajoutee plus tard par l'administrateur reste a faire
    function Complete-Phase {
        $alertes = @(Get-Etapes 5 | Where-Object { (Get-Fiche 5 $_.Id).Statut -eq 'avertissement' -and -not (Test-Decochee 5 $_) }).Count
        $script:Etat.Sessions['5'].Fin = Get-Horodatage
        Save-Etat
        Write-Journal 'OK' (T 'log_phase_fin' 5, $alertes)
        $script:FinPhase = @{ Phase = 5; Alertes = $alertes }
        Stop-Execution
        Start-Delayed 50 {
            Show-FenetrePrincipale
            if ($script:FinPhase.Alertes) { [void](Show-Msg (T 'phase_finie_alertes_utilisateur' $script:FinPhase.Alertes)) } else { [void](Show-Msg (T 'phase_finie')) }
        }
    }

    # --- Ecrans : choix de la societe, pas a pas (une etape par ecran), tuiles (toutes les etapes)
    # Dessines en WPF, livre avec Windows, dans la fenetre habituelle. Tout est refait a chaque changement : l'etat est dans $Poste.
    foreach ($nom in 'PresentationFramework', 'PresentationCore', 'WindowsBase', 'System.Xaml', 'WindowsFormsIntegration') { Add-Type -AssemblyName $nom }
    $Poste = @{ Vue = 'societe'; Guide = [bool]$PremiereSession; Etape = ''; Lancee = ''; Societes = @(); Societe = $null; Hote = $null; Racine = $null; Xaml = ''; Suivi = $null; Carte = $null; Ouverte = $null; C = @{} }
    $CouleursPoste = @{
        clair  = @{ Fond = '#EAF0F4'; Carte = '#FFFFFF'; Survol = '#DCE7ED'; Texte = '#22313A'; Discret = '#465A66'; Bord = '#C3D0D8'; Vert = '#178A5B'; Fait = '#0F6B45'; Lien = '#1B6CB8'; Alerte = '#9A4B00'; Barre = '#CBD7DE'; Grand = '#CDE6F8' }
        sombre = @{ Fond = '#1E1E1E'; Carte = '#2A2A2D'; Survol = '#3E3E44'; Texte = '#F1F1F1'; Discret = '#B9BDC1'; Bord = '#4A4A50'; Vert = '#178A5B'; Fait = '#6CCB9A'; Lien = '#7CB9F5'; Alerte = '#FFC83D'; Barre = '#45454B'; Grand = '#26343D' }
    }

    # Clair ou sombre comme Windows, sauf si l'utilisateur a clique sur le bouton depuis le dernier changement de Windows
    function Get-ModeWindows {
        $reglage = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction SilentlyContinue
        if ($reglage.AppsUseLightTheme -eq 0) { 'sombre' } else { 'clair' }
    }
    function Set-CouleursPoste {
        $mode = Get-ModeWindows
        try { if ([string](Import-Valeurs)['Couleurs'] -match "^(clair|sombre)/$mode$") { $mode = $Matches[1] } } catch { }
        $c = $CouleursPoste[$mode]
        $Poste.Mode = $mode
        $Poste.C = $c
        $env:IPC_COULEURS = $mode   # lu par les fenetres des etapes, voir _commun.ps1
        $palette = @{ Back = $c.Fond; Panel = $c.Carte; Control = $c.Carte; ControlHover = $c.Survol; Text = $c.Texte; Muted = $c.Discret; Accent = $c.Vert; Border = $c.Bord; Warning = $c.Alerte; Caution = $c.Alerte; Success = $c.Fait }
        foreach ($nom in $palette.Keys) { $script:Pal[$nom] = [System.Drawing.ColorTranslator]::FromHtml($palette[$nom]) }
        $script:Pal.AccentText = [System.Drawing.Color]::White
        $script:Pal.DarkTitleBar = $mode -eq 'sombre'
        if (Test-Ui) {
            $script:Ui.Form.BackColor = $script:Pal.Back
            $sombre = [int]$script:Pal.DarkTitleBar
            foreach ($attribut in 20, 19) { if ([TemplateNative]::DwmSetWindowAttribute($script:Ui.Form.Handle, $attribut, [ref]$sombre, 4) -eq 0) { break } }
        }
    }

    # Etapes de ce Windows, avec leur presentation, lue dans l'en-tete du script : Nom, Groupe, Image, Bouton, Aide (facultatifs)
    function Get-EtapesPoste {
        foreach ($etape in @(Get-Etapes 5 | Where-Object { -not $_.AutreWindows })) {
            $etape.Nom = $etape.Titre
            $etape.Groupe = T 'poste_autres'
            $etape.Image = 'defaut'
            $etape.Bouton = T 'poste_configurer'
            $etape.Aide = ''
            foreach ($ligne in (Get-Content -LiteralPath $etape.Chemin -TotalCount 30 -Encoding UTF8)) {
                if ($ligne -match '^\s*#\s*(Nom|Groupe|Image|Bouton|Aide)\s*:\s*(.+?)\s*$') { $etape[$Matches[1]] = $Matches[2] }
            }
            $statut = [string](Get-Fiche 5 $etape.Id).Statut
            $etape.Etat = switch ($statut) { 'ok' { 'fait' } 'forcee' { 'fait' } 'ignoree' { 'pasbesoin' } 'attente' { 'afaire' } default { 'arevoir' } }
            if ($script:Execution -and $script:Execution.Etape -and $script:Execution.Etape.Id -eq $etape.Id) { $etape.Etat = 'encours' }
            $etape.Finie = $StatutsFinis -contains $statut
            $etape
        }
    }

    # Etape suivante a faire, ou les tuiles s'il n'y en a plus apres celle-ci
    # Pas a pas ($Poste.Guide) : etape suivante. Sinon, ou s'il ne reste rien a faire : les tuiles.
    # Le pas a pas vient seulement de la premiere session (-PremiereSession) ou du bouton "Me guider".
    function Move-Suite([string]$Apres = '') {
        $etapes = @(Get-EtapesPoste)
        $rang = [array]::IndexOf(@($etapes | ForEach-Object { $_.Id }), $Apres)
        $suite = $etapes | Select-Object -Skip ($rang + 1) | Where-Object { -not $_.Finie } | Select-Object -First 1
        if ($suite -and $Poste.Guide) { $Poste.Vue = 'pas'; $Poste.Etape = $suite.Id } else { $Poste.Vue = 'tuiles'; $Poste.Guide = $false }
    }

    function ConvertTo-Xaml([string]$Texte) {
        $texte = [System.Security.SecurityElement]::Escape($Texte) -replace '\r?\n', '&#10;'
        if ($texte.StartsWith('{')) { $texte = "{}$texte" }
        return $texte
    }
    # $Largeur : place laissee a une image plus large que haute, comme un logo ; sinon $Taille
    function Get-ImagePoste([string]$Dossier, [string]$Nom, [int]$Taille, [int]$Largeur = $Taille) {
        $racine = Join-Path (Join-Path (Get-DossierProgramme) $DataFolderName) "icones\$Dossier"
        $suffixes = @($(if ($Poste.Mode -eq 'sombre') { '-sombre' }), '')
        foreach ($fichier in @($Nom, 'defaut')) {
            foreach ($suffixe in $suffixes) {
                $chemin = Join-Path $racine "$fichier$suffixe.png"
                if (-not $fichier -or -not (Test-Path -LiteralPath $chemin)) { continue }
                $adresse = ConvertTo-Xaml ([Uri]$chemin).AbsoluteUri
                return "<Image MaxWidth='$Largeur' Height='$Taille' Stretch='Uniform' RenderOptions.BitmapScalingMode='HighQuality'><Image.Source><BitmapImage UriSource='$adresse' CacheOption='OnLoad'/></Image.Source></Image>"
            }
        }
        return "<Border Width='$Taille' Height='$Taille'/>"
    }
    function Get-TexteXaml([string]$Texte, [int]$Taille, [string]$Couleur = 'Texte', [string]$Attributs = '') {
        "<TextBlock Text='$(ConvertTo-Xaml $Texte)' FontSize='$Taille' Foreground='$($Poste.C[$Couleur])' TextWrapping='Wrap' $Attributs/>"
    }
    # $Style : Principal, Secondaire, Lien ou Carte. $Action : voir Invoke-ActionPoste
    function Get-BoutonXaml([string]$Texte, [string]$Action, [string]$Style, [string]$Attributs = '') {
        "<Button Content='$(ConvertTo-Xaml $Texte)' Tag='$(ConvertTo-Xaml $Action)' Style='{StaticResource $Style}' $Attributs/>"
    }
    # Pastille et texte de l'etat d'une etape ; sans texte sous les petites images
    function Get-EtatXaml([string]$Etat, [switch]$Pastille) {
        $c = $Poste.C
        $signe = switch ($Etat) { 'fait' { '&#xE73E;' } 'pasbesoin' { '&#xE738;' } 'arevoir' { '!' } default { '' } }
        $couleur = switch ($Etat) { 'fait' { 'Fait' } 'arevoir' { 'Alerte' } 'encours' { 'Lien' } default { 'Discret' } }
        $police = if ($Etat -eq 'arevoir') { 'Segoe UI' } else { 'Segoe MDL2 Assets' }
        $fond = if ($signe) { $c[$couleur] } else { 'Transparent' }
        $rond = "<Border Width='16' Height='16' CornerRadius='8' Background='$fond' BorderBrush='$($c[$couleur])' BorderThickness='1.5'><TextBlock Text='$signe' FontFamily='$police' FontWeight='Bold' FontSize='10' Foreground='$($c.Carte)' HorizontalAlignment='Center' VerticalAlignment='Center'/></Border>"
        if ($Pastille) { if ($signe) { return $rond } else { return '' } }
        "<StackPanel Orientation='Horizontal' HorizontalAlignment='Center' Margin='0,6,0,0'>$rond$(Get-TexteXaml (T "poste_$Etat") 13 $couleur "Margin='6,0,0,0' VerticalAlignment='Center'")</StackPanel>"
    }

    function Get-StylesXaml {
        $c = $Poste.C
        $style = {
            param($nom, $rayon, $fond, $survol, $texte, $bord, $taille, $marge)
            @"
<Style x:Key='$nom' TargetType='Button'>
  <Setter Property='Background' Value='$fond'/><Setter Property='Foreground' Value='$texte'/><Setter Property='BorderBrush' Value='$bord'/>
  <Setter Property='BorderThickness' Value='1'/><Setter Property='Padding' Value='$marge'/><Setter Property='FontSize' Value='$taille'/><Setter Property='Cursor' Value='Hand'/>
  <Setter Property='FocusVisualStyle' Value='{x:Null}'/>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Button'>
    <Border x:Name='bord' CornerRadius='$rayon' Background='{TemplateBinding Background}' BorderBrush='{TemplateBinding BorderBrush}' BorderThickness='{TemplateBinding BorderThickness}' Padding='{TemplateBinding Padding}'>
      <ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center'/></Border>
    <ControlTemplate.Triggers>
      <Trigger Property='IsMouseOver' Value='True'><Setter TargetName='bord' Property='Background' Value='$survol'/></Trigger>
      <Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='bord' Property='BorderBrush' Value='$($c.Lien)'/></Trigger>
      <Trigger Property='IsEnabled' Value='False'><Setter TargetName='bord' Property='Opacity' Value='0.55'/></Trigger>
    </ControlTemplate.Triggers>
  </ControlTemplate></Setter.Value></Setter>
</Style>
"@
        }
        & $style 'Principal' 8 $c.Vert '#12704A' '#FFFFFF' $c.Vert 16 '20,0'
        & $style 'Secondaire' 8 $c.Carte $c.Survol $c.Texte $c.Bord 16 '20,0'
        & $style 'Lien' 4 'Transparent' $c.Survol $c.Lien 'Transparent' 14 '8,4'
        & $style 'Carte' 12 $c.Carte $c.Survol $c.Texte $c.Bord 14 '4'
    }

    function Get-BoutonCouleurs {
        $signe = if ($Poste.Mode -eq 'sombre') { '&#xE706;' } else { '&#xE708;' }   # soleil, lune
        $aide = ConvertTo-Xaml (T $(if ($Poste.Mode -eq 'sombre') { 'poste_clair' } else { 'poste_sombre' }))
        $reglages = ConvertTo-Xaml (T 'settings')
        "<StackPanel Orientation='Horizontal'><Button Tag='couleurs' Style='{StaticResource Secondaire}' Width='44' Height='44' Padding='0' ToolTip='$aide' AutomationProperties.Name='$aide'><TextBlock Text='$signe' FontFamily='Segoe MDL2 Assets' FontSize='18'/></Button><Button Tag='reglages' IsEnabled='$(-not $script:Execution)' Style='{StaticResource Secondaire}' Width='44' Height='44' Padding='0' Margin='8,0,0,0' ToolTip='$reglages' AutomationProperties.Name='$reglages'><TextBlock Text='&#xE713;' FontFamily='Segoe MDL2 Assets' FontSize='18'/></Button></StackPanel>"
    }

    function Get-EcranSociete {
        # Au-dela de 8 societes : trois rangees moins hautes, pour tout voir sans defiler. 9 : trois par trois.
        $nombre = @($Poste.Societes).Count
        $colonnes = if ($nombre -eq 9) { 3 } else { 4 }
        $taille = if ($nombre -gt 8) { "Width='$(if ($colonnes -eq 3) { 250 } else { 203 })' Height='150' Margin='6'" } else { "Width='203' Height='180' Margin='7'" }
        $cartes = foreach ($societe in $Poste.Societes) {
            $image = if ($societe.Icone) { [string]$societe.Icone } else { [System.IO.Path]::GetFileNameWithoutExtension([string]$societe.FondEcran) }
            $nom = ConvertTo-Xaml ([string]$societe.Nom)
            "<Button Tag='societe:$nom' AutomationProperties.Name='$nom' Style='{StaticResource Carte}' $taille><StackPanel>$(Get-ImagePoste 'societes' $image 84 175)$(Get-TexteXaml $societe.Nom 17 'Texte' "FontWeight='SemiBold' TextAlignment='Center' Margin='0,8,0,2'")$(Get-TexteXaml $societe.Description 13 'Discret' "TextAlignment='Center'")</StackPanel></Button>"
        }
        $lignes = for ($i = 0; $i -lt @($cartes).Count; $i += $colonnes) { "<StackPanel Orientation='Horizontal' HorizontalAlignment='Center'>$(@($cartes | Select-Object -Skip $i -First $colonnes) -join '')</StackPanel>" }
        @"
<ScrollViewer VerticalScrollBarVisibility='Auto'><StackPanel VerticalAlignment='Center' Margin='0,16'>
$(Get-TexteXaml (T 'poste_bonjour') 32 'Texte' "FontWeight='Bold' HorizontalAlignment='Center'")
$(Get-TexteXaml (T 'poste_societe_aide') 16 'Discret' "HorizontalAlignment='Center' Margin='0,6,0,18'")
$($lignes -join '')
</StackPanel></ScrollViewer>
<Border HorizontalAlignment='Right' VerticalAlignment='Top' Margin='0,20,28,0'>$(Get-BoutonCouleurs)</Border>
"@
    }

    function Get-EcranPas([object[]]$Etapes) {
        $c = $Poste.C
        $rang = [math]::Max(0, [array]::IndexOf(@($Etapes | ForEach-Object { $_.Id }), $Poste.Etape))
        $etape = $Etapes[$rang]
        $id = ConvertTo-Xaml $etape.Id
        $grand = "Height='54' FontSize='17' Margin='0,0,0,12'"
        $message = ''
        if ($etape.Etat -eq 'encours') {
            $boutons = "$(Get-TexteXaml (T 'poste_repondre') 16 'Lien' "Margin='0,0,0,8'")<TextBlock x:Name='suivi' FontSize='14' Foreground='$($c.Discret)' Margin='0,0,0,16'/>$(Get-BoutonXaml (T 'arreter') 'arreter' 'Secondaire' $grand)"
        } else {
            $bouton = switch ($etape.Etat) { 'afaire' { $etape.Bouton } 'arevoir' { T 'poste_reessayer' } default { T 'poste_refaire' } }
            $boutons = Get-BoutonXaml $bouton "lancer:$($etape.Id)" 'Principal' $grand
            if ($etape.Etat -eq 'afaire' -or -not $etape.Finie) { $boutons += Get-BoutonXaml (T 'poste_passer') "passer:$($etape.Id)" 'Secondaire' $grand }
            else { $boutons += Get-BoutonXaml (T 'poste_continuer') "suite:$($etape.Id)" 'Secondaire' $grand }
            if ($etape.Etat -eq 'arevoir') {
                $texte = [string](Get-Fiche 5 $etape.Id).Message
                if (-not $texte) { $texte = T 'msg_interrompue' }
                $message = "<Border BorderBrush='$($c.Alerte)' BorderThickness='1' CornerRadius='8' Padding='12,8' Margin='0,0,0,16'><StackPanel>$(Get-TexteXaml $texte 14 'Alerte' "MaxHeight='96' TextTrimming='CharacterEllipsis'")$(Get-BoutonXaml (T 'journal') "journal:$($etape.Id)" 'Lien' "HorizontalAlignment='Left' Margin='-8,4,0,0'")</StackPanel></Border>"
            }
        }
        $actif = -not $script:Execution
        $petites = foreach ($autre in @($Etapes | Where-Object { $Poste.Guide })) {   # hors du pas a pas, cet ecran montre une seule etape, qui a eu un souci
            $bord = if ($autre.Id -eq $etape.Id) { "BorderBrush='$($c.Vert)' BorderThickness='3'" } else { '' }
            $nom = ConvertTo-Xaml $autre.Nom
            "<Grid Margin='0,0,10,0'><Button Tag='voir:$(ConvertTo-Xaml $autre.Id)' IsEnabled='$actif' ToolTip='$nom' AutomationProperties.Name='$nom' Style='{StaticResource Carte}' Width='58' Height='58' $bord>$(Get-ImagePoste 'etapes' $autre.Image 36)</Button><Border HorizontalAlignment='Right' VerticalAlignment='Bottom' Margin='0,0,-5,-5' IsHitTestVisible='False'>$(Get-EtatXaml $autre.Etat -Pastille)</Border></Grid>"
        }
        @"
<Grid><Grid.RowDefinitions><RowDefinition/><RowDefinition Height='104'/></Grid.RowDefinitions><Grid.ColumnDefinitions><ColumnDefinition Width='350'/><ColumnDefinition/></Grid.ColumnDefinitions>
<Border Background='$($c.Grand)'>$(Get-ImagePoste 'etapes' $etape.Image 232)</Border>
<Border Grid.Column='1' Background='$($c.Carte)' Padding='48,0'><StackPanel VerticalAlignment='Center'>
$(if ($Poste.Guide) { Get-TexteXaml (T 'poste_etape' ($rang + 1), $Etapes.Count) 15 'Discret' })
$(Get-TexteXaml $etape.Nom 36 'Texte' "FontWeight='Bold' Margin='0,6,0,8'")
$(Get-TexteXaml $etape.Aide 17 'Discret' "LineHeight='26' Margin='0,0,0,24'")
$message$boutons
</StackPanel></Border>
<Border Grid.Column='1' HorizontalAlignment='Right' VerticalAlignment='Top' Margin='0,20,28,0'>$(Get-BoutonCouleurs)</Border>
<DockPanel Grid.Row='1' Grid.ColumnSpan='2' Margin='28,0'>
$(Get-BoutonXaml (T 'poste_voir') 'tuiles' 'Secondaire' "DockPanel.Dock='Right' Height='46' IsEnabled='$actif' VerticalAlignment='Center'")
<Viewbox StretchDirection='DownOnly' HorizontalAlignment='Left' Margin='0,0,16,0'><StackPanel Orientation='Horizontal' Margin='0,8'>$($petites -join '')</StackPanel></Viewbox>
</DockPanel></Grid>
"@
    }

    function Get-EcranTuiles([object[]]$Etapes) {
        $c = $Poste.C
        $actif = -not $script:Execution
        $finies = @($Etapes | Where-Object { $_.Finie }).Count
        $suite = $Etapes | Where-Object { -not $_.Finie } | Select-Object -First 1
        $groupes = [ordered]@{}
        # Toutes les tuiles visibles sans defiler, jusqu'a 3 rangees : elles sont reduites si besoin
        $rangees = [math]::Ceiling(($Etapes | Group-Object { $_.Groupe } | Measure-Object Count -Maximum).Maximum / 2)
        $hauteur = [int][math]::Max(128, [math]::Min(152, [math]::Floor(464 / $rangees) - 8))
        foreach ($etape in $Etapes) {
            $id = ConvertTo-Xaml $etape.Id
            $nom = ConvertTo-Xaml $etape.Nom
            $bord = if (($actif -and $suite -and $suite.Id -eq $etape.Id) -or $etape.Etat -eq 'encours') { "BorderBrush='$($c.Vert)' BorderThickness='3'" } else { '' }
            $fiche = Get-Fiche 5 $etape.Id
            $aide = ConvertTo-Xaml ((@($etape.Aide, $fiche.Message) | Where-Object { $_ }) -join "`n")
            $groupes[$etape.Groupe] += "<Button Tag='tuile:$id' IsEnabled='$actif' ToolTip='$aide' ToolTipService.ShowOnDisabled='True' AutomationProperties.Name='$nom' Style='{StaticResource Carte}' Height='$hauteur' Margin='4' $bord><StackPanel>$(Get-ImagePoste 'etapes' $etape.Image ([math]::Max(36, $hauteur - 92)))$(Get-TexteXaml $etape.Nom 14 'Texte' "FontWeight='SemiBold' TextAlignment='Center' Margin='0,8,0,0'")$(Get-EtatXaml $etape.Etat)</StackPanel></Button>"
        }
        $colonnes = foreach ($groupe in $groupes.Keys) { "<StackPanel Margin='4,0'>$(Get-TexteXaml $groupe 19 'Texte' "FontWeight='SemiBold' Margin='6,0,0,6'")<UniformGrid Columns='2'>$($groupes[$groupe])</UniformGrid></StackPanel>" }
        $aide = if ($suite) { T 'poste_tuiles_aide' } else { T 'poste_tout_fait' }
        $societe = ''
        if ($Poste.Societe) {
            $image = if ($Poste.Societe.Icone) { [string]$Poste.Societe.Icone } else { [System.IO.Path]::GetFileNameWithoutExtension([string]$Poste.Societe.FondEcran) }
            $societe = "<Button Tag='changer' IsEnabled='$actif' AutomationProperties.Name='$(ConvertTo-Xaml (T 'poste_changer'))' Style='{StaticResource Secondaire}' Padding='12,6' Margin='0,0,12,0'><StackPanel Orientation='Horizontal'>$(Get-ImagePoste 'societes' $image 44 92)<StackPanel Margin='12,0,0,0'>$(Get-TexteXaml $Poste.Societe.Nom 15 'Texte' "FontWeight='SemiBold'")$(Get-TexteXaml (T 'poste_changer') 13 'Lien')</StackPanel></StackPanel></Button>"
        }
        $boutons = if (-not $actif) { Get-BoutonXaml (T 'arreter') 'arreter' 'Secondaire' "Height='46'" }
            elseif ($suite) { (Get-BoutonXaml (T 'poste_tout') 'tout' 'Secondaire' "Height='46' Margin='0,0,12,0'") + (Get-BoutonXaml (T 'poste_suite') 'suite:' 'Principal' "Height='46'") }
        @"
<DockPanel Margin='28,18,28,18'>
<DockPanel DockPanel.Dock='Top' Margin='4,0,4,12'><StackPanel DockPanel.Dock='Right' Orientation='Horizontal' VerticalAlignment='Center'>$societe$(Get-BoutonCouleurs)</StackPanel>
<StackPanel>$(Get-TexteXaml (T 'app_title') 28 'Texte' "FontWeight='Bold'")$(Get-TexteXaml $aide 15 'Discret' "Margin='0,2,0,0'")</StackPanel></DockPanel>
<DockPanel DockPanel.Dock='Bottom' Margin='4,8,4,0'><StackPanel DockPanel.Dock='Right' Orientation='Horizontal' Margin='24,0,0,0'>$(Get-BoutonXaml (T 'journaux') 'journal:' 'Lien' "Margin='0,0,12,0' VerticalAlignment='Center'")$boutons</StackPanel>
<StackPanel VerticalAlignment='Center'><DockPanel>$(Get-TexteXaml (T 'poste_progres' $finies, $Etapes.Count) 14 'Texte' "DockPanel.Dock='Left'")<TextBlock x:Name='suivi' FontSize='14' Foreground='$($c.Discret)' Margin='16,0,0,0' TextTrimming='CharacterEllipsis'/></DockPanel>
<Grid Margin='0,6,0,0'><Grid.ColumnDefinitions><ColumnDefinition Width='$finies*'/><ColumnDefinition Width='$($Etapes.Count - $finies)*'/></Grid.ColumnDefinitions><Border Height='10' CornerRadius='5' Background='$($c.Barre)' Grid.ColumnSpan='2'/><Border Height='10' CornerRadius='5' Background='$($c.Vert)'/></Grid></StackPanel></DockPanel>
<ScrollViewer VerticalScrollBarVisibility='Auto'><UniformGrid Rows='1' VerticalAlignment='Center'>$($colonnes -join '')</UniformGrid></ScrollViewer>
</DockPanel>
"@
    }

    function Show-Poste {
        $etapes = @(Get-EtapesPoste)
        $contenu = if ($Poste.Vue -eq 'societe') { Get-EcranSociete }
            elseif ($etapes.Count -eq 0) { Get-TexteXaml (T 'aucune_etape') 18 'Texte' "HorizontalAlignment='Center' VerticalAlignment='Center'" }
            elseif ($script:ErreurEtat) { Get-TexteXaml $script:ErreurEtat 18 'Alerte' "Margin='48' VerticalAlignment='Center'" }
            elseif ($Poste.Vue -eq 'pas') { Get-EcranPas $etapes }
            else { Get-EcranTuiles $etapes }
        # Viewbox : tout reste visible sur un petit ecran
        $xaml = "<Viewbox xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'><Grid Width='920' Height='668' Background='$($Poste.C.Fond)' TextElement.FontFamily='Segoe UI'><Grid.Resources>$((Get-StylesXaml) -join '')</Grid.Resources>$contenu</Grid></Viewbox>"
        if ($xaml -ceq $Poste.Xaml) { return }
        $ecran = [System.Windows.Markup.XamlReader]::Parse($xaml)
        $Poste.Racine.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString($Poste.C.Fond)
        $Poste.Racine.Children.Clear()
        [void]$Poste.Racine.Children.Add($ecran)
        $Poste.Suivi = [System.Windows.LogicalTreeHelper]::FindLogicalNode($ecran, 'suivi')
        $Poste.Xaml = $xaml
        $Poste.Carte = $null   # effacee avec l'ancien ecran
    }

    # Vrai entre le clic et l'ouverture de la fenetre de l'etape
    function Test-LancementEtape {
        $run = $script:Execution
        if (-not $run -or -not $run.Proc -or $run.Arret) { return $false }
        if ([object]::ReferenceEquals($Poste.Ouverte, $run.Proc)) { return $false }   # fenetre deja vue, peut-etre refermee depuis
        $ouverte = $true
        try {
            $run.Proc.Refresh()
            # Reponses deja donnees, ou travail commence : aucune fenetre a attendre
            $ouverte = $run.Proc.MainWindowHandle -ne [IntPtr]::Zero -or $run.Progres -ge 0 -or (Test-Path -LiteralPath (Join-Path (Get-DossierReponses) "phase$($run.Phase)_$($run.Etape.Id).json"))
        } catch { }   # etape terminee entre-temps
        if ($ouverte) { $Poste.Ouverte = $run.Proc }
        return -not $ouverte
    }

    # Carte "Lancement en cours..." avec un cercle qui tourne, posee sur l'ecran. Dessinee en WPF : aucune image a charger.
    function Update-Lancement {
        if (-not (Test-LancementEtape)) {
            if ($Poste.Carte) { $Poste.Racine.Children.Remove($Poste.Carte); $Poste.Carte = $null }
            return
        }
        if ($Poste.Carte) { return }
        $id = $script:Execution.Etape.Id
        $nom = [string](Get-EtapesPoste | Where-Object { $_.Id -eq $id } | Select-Object -First 1).Nom
        $c = $Poste.C
        # Une etape par ecran : sur son image, a gauche, pour laisser le texte et Arreter visibles
        $place = if ($Poste.Vue -eq 'pas') { "HorizontalAlignment='Left' Width='310' Margin='20,0,0,104' Padding='20,28'" } else { "HorizontalAlignment='Center' MinWidth='320' MaxWidth='520' Padding='40,28'" }
        $xaml = @"
<Viewbox xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml' IsHitTestVisible='False'><Grid Width='920' Height='668' TextElement.FontFamily='Segoe UI'>
<Border $place VerticalAlignment='Center' CornerRadius='12' Background='$($c.Carte)' BorderBrush='$($c.Vert)' BorderThickness='2'><StackPanel>
<Grid Width='52' Height='52' Margin='0,0,0,16'><Ellipse Stroke='$($c.Barre)' StrokeThickness='5'/>
<Path Data='M 26,2.5 A 23.5,23.5 0 0 1 49.5,26' Stroke='$($c.Vert)' StrokeThickness='5' StrokeStartLineCap='Round' StrokeEndLineCap='Round'><Path.RenderTransform><RotateTransform CenterX='26' CenterY='26'/></Path.RenderTransform>
<Path.Triggers><EventTrigger RoutedEvent='FrameworkElement.Loaded'><BeginStoryboard><Storyboard><DoubleAnimation Storyboard.TargetProperty='(UIElement.RenderTransform).(RotateTransform.Angle)' From='0' To='360' Duration='0:0:1' RepeatBehavior='Forever'/></Storyboard></BeginStoryboard></EventTrigger></Path.Triggers></Path></Grid>
$(Get-TexteXaml $nom 20 'Texte' "FontWeight='SemiBold' TextAlignment='Center'")
$(Get-TexteXaml (T 'poste_lancement') 16 'Discret' "TextAlignment='Center' Margin='0,4,0,0'")
</StackPanel></Border></Grid></Viewbox>
"@
        $Poste.Carte = [System.Windows.Markup.XamlReader]::Parse($xaml)
        [void]$Poste.Racine.Children.Add($Poste.Carte)
    }

    # Roue dentee : reset de ce compte seulement, sans droits administrateur
    function Show-ReglagesPoste {
        $form = New-BaseForm "$AppName - $(T 'settings_title')" 420 176
        $form.MinimizeBox = $false
        [void](New-Label $form (T 'poste_reset_aide') 16 14 388 44)
        $reset = New-Btn $form (T 'reset_bouton') 16 66 388 40 {
            if (-not (Show-Msg (T 'poste_reset_confirmer') -YesNo -Warn)) { return }
            try { Reset-Poste } catch { [void](Show-Msg (T 'action_failed' $_.Exception.GetBaseException().Message) -Warn) }
        }
        $reset.ForeColor = $script:Pal.Warning
        $reset.FlatAppearance.BorderColor = $script:Pal.Warning
        [void](New-Label $form "v$Version" 16 134 150 -Muted)
        [void](New-CloseBtn $form $form 308 130)
        Show-Dialog $form
        $form.Dispose()
    }

    # Efface l'avancement, les choix et les journaux de ce compte, puis rouvre la fenetre comme la premiere fois
    function Reset-Poste {
        $ancien = "$($script:DataDir).efface-$((Get-Date).ToString('yyyyMMdd-HHmmss'))"
        [System.IO.Directory]::Move($script:DataDir, $ancien)   # echoue si un fichier est ouvert : rien n'est efface
        $script:CanSave = $false
        Remove-Item -LiteralPath $ancien -Recurse -Force -ErrorAction SilentlyContinue
        [void](Start-Copie -Options '-Utilisateur -SansMiseAJour')
        Stop-App
    }

    # $Action : "nom" ou "nom:valeur", mis dans Tag par les ecrans
    function Invoke-ActionPoste([string]$Action) {
        $nom, $valeur = $Action -split ':', 2
        if ($nom -eq 'arreter') {
            if ($script:Execution -and (Show-Msg (T 'arreter_confirmer') -YesNo -Warn) -and $script:Execution) { $script:Execution.RelanceDirecte = $false; Stop-ProcessusEtape 'stop' }
            return
        }
        if ($nom -eq 'couleurs') {
            $valeurs = Import-Valeurs
            $valeurs['Couleurs'] = "$(if ($Poste.Mode -eq 'sombre') { 'clair' } else { 'sombre' })/$(Get-ModeWindows)"
            Export-Valeurs $valeurs
            Set-CouleursPoste
            Update-Affichage
            return
        }
        if ($nom -eq 'journal') { Open-JournalPoste $valeur; return }
        if ($script:Execution) { return }
        switch ($nom) {
            'societe' {
                $Poste.Societe = $Poste.Societes | Where-Object { $_.Nom -eq $valeur } | Select-Object -First 1
                $valeurs = Import-Valeurs
                $valeurs['Societe'] = [string]$Poste.Societe.Nom
                Export-Valeurs $valeurs
                Move-Suite
            }
            'reglages' { Show-ReglagesPoste; return }
            'changer' { $Poste.Vue = 'societe' }
            'tuiles'  { $Poste.Vue = 'tuiles'; $Poste.Guide = $false }
            'voir'    { $Poste.Etape = $valeur }
            'suite'   { if (-not $valeur) { $Poste.Guide = $true }; Move-Suite $valeur }   # sans valeur : bouton "Me guider"
            'tout'    { Start-Execution; return }
            'passer'  { if (-not (Set-StatutEtape 5 $valeur 'ignoree')) { return }; Move-Suite $valeur }
            'lancer'  { Start-EtapePoste $valeur; return }
            'tuile'   {
                # Un souci : montrer d'abord ce qui s'est passe
                if (@(Get-EtapesPoste | Where-Object { $_.Id -eq $valeur -and $_.Etat -eq 'arevoir' }).Count) { $Poste.Vue = 'pas'; $Poste.Etape = $valeur }
                else { Start-EtapePoste $valeur; return }
            }
        }
        Update-Affichage
    }

    function Start-EtapePoste([string]$Id) {
        $Poste.Lancee = $Id
        if (-not $script:Execution) { Clear-Reponse 5 $Id }   # reponse gardee d'un lancement arrete : sans cela, la fenetre de l'etape ne s'ouvrirait pas
        Start-EtapeForcee 5 $Id -Relance
        if (-not $script:Execution) { $Poste.Lancee = '' }
    }

    # Journal d'une etape, ou dossier des journaux
    function Open-JournalPoste([string]$Id) {
        $fichier = if ($Id) { [string](Get-Fiche 5 $Id).Journal }
        if ($fichier -and (Test-Path -LiteralPath $fichier)) { Start-Process -FilePath 'notepad.exe' -ArgumentList ('"{0}"' -f $fichier) }
        else { Open-JournalSelection }
    }

    function Update-Affichage {
        if (-not (Test-Ui) -or -not $Poste.Racine) { return }
        if (-not $script:Execution) {
            Set-CouleursPoste   # l'etape du theme a pu changer Windows
            if ($Poste.Lancee) {
                $id = $Poste.Lancee
                $Poste.Lancee = ''
                if (@('ok', 'ignoree') -notcontains (Get-Fiche 5 $id).Statut) { $Poste.Vue = 'pas'; $Poste.Etape = $id }
                elseif ($Poste.Vue -eq 'pas') { Move-Suite $id }
            }
        }
        Show-Poste
        Update-Progression
    }

    function Update-Progression {
        Update-Lancement
        $run = $script:Execution
        if (-not $Poste.Suivi -or -not $run -or -not $run.Proc) { return }
        $texte = Format-Duree $run.Chrono.Elapsed.TotalSeconds
        if ($run.Progres -ge 0) { $texte += "   |   $($run.Progres) %" }
        $Poste.Suivi.Text = $texte
    }

    # Une etape lancee seule montre son souci sur son ecran, avec Reessayer
    $ResoudreBlocage = ${function:Resolve-Blocage}
    function Resolve-Blocage { if (-not $script:Blocage.Cible) { & $ResoudreBlocage } }
    function Get-RisquesForcage([int]$Phase, [string]$Id, [switch]$Relance) { }   # l'ordre des etapes est libre

    function Set-FenetreUtilisateur($Form) {
        $Form.Text = $AppName
        foreach ($controle in @($Form.Controls)) { $controle.Visible = $false }
        # Petit ecran, ou Windows zoome : la fenetre est reduite pour tenir
        $zone = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $Form.ClientSize = New-Object System.Drawing.Size((S 400), (S 200))   # WinForms coupe une fenetre plus grande que l'ecran : bords faux
        $bords = New-Object System.Drawing.Size(($Form.Width - $Form.ClientSize.Width), ($Form.Height - $Form.ClientSize.Height))
        $echelle = [math]::Min(1.0, [math]::Min(($zone.Width - $bords.Width - (S 8)) / (S 920), ($zone.Height - $bords.Height - (S 8)) / (S 668)))   # 1.0 : avec 1, PowerShell arrondit
        $Form.ClientSize = New-Object System.Drawing.Size([int]((S 920) * $echelle), [int]((S 668) * $echelle))
        $Poste.Racine = New-Object System.Windows.Controls.Grid
        $Poste.Racine.Focusable = $true   # recoit le clavier a l'ouverture, sinon la premiere societe parait choisie
        $Poste.Racine.FocusVisualStyle = $null
        $Poste.Racine.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, [System.Windows.RoutedEventHandler]{
            param($source, $evenement)
            $action = [string]$evenement.OriginalSource.Tag
            if (-not $action) { return }   # une barre de defilement a aussi des boutons
            try { Invoke-ActionPoste $action } catch { [void](Show-Msg (T 'action_failed' $_.Exception.Message) -Warn) }
        })
        $Poste.Hote = New-Object System.Windows.Forms.Integration.ElementHost
        $Poste.Hote.Dock = 'Fill'
        $Poste.Hote.BackColor = $script:Pal.Back   # pas de blanc avant le premier dessin
        $Poste.Hote.Child = $Poste.Racine
        $Form.Controls.Add($Poste.Hote)
        # Dessine tout de suite : sinon la fenetre reste blanche pendant le demarrage
        $Form.Add_Shown({ $Poste.Racine.Dispatcher.Invoke([action]{ }, [System.Windows.Threading.DispatcherPriority]::ContextIdle) })
        $Poste.Xaml = ''
        $Poste.Societes = @(Get-Societes)
        # Societe de la derniere fois. La premiere fois, ou si elle n'est plus dans les reglages : a choisir, sans proposition d'avance
        $derniere = try { [string](Import-Valeurs)['Societe'] } catch { '' }
        $Poste.Societe = $Poste.Societes | Where-Object { $_.Nom -eq $derniere } | Select-Object -First 1
        if ($Poste.Societes.Count -and -not $Poste.Societe) { $Poste.Vue = 'societe' } else { Move-Suite }
    }

    # Retourne $true si la fenetre doit s'ouvrir
    function Initialize-Application {
        $script:Session = Get-InfoSession
        if ($PremiereSession -and -not $SansMiseAJour) {
            # Une seule ouverture automatique, meme si la fenetre est fermee avant la fin
            $lien = Join-Path ([Environment]::GetFolderPath('Startup')) $NomLienUtilisateur
            Remove-Item -LiteralPath $lien -Force -ErrorAction SilentlyContinue
            Set-DataDir ''
            try { Clear-AncienPoste } catch { }   # essaye de nouveau plus bas
            if ($script:Session.MembreAdmin -or (Test-Path -LiteralPath $script:ConfigPath)) {
                $script:FenetreVue = $true   # fermeture voulue : pas de message "n'a pas pu s'ouvrir"
                return $false
            }
        }
        $script:Session.Eleve = $true   # dans ce mode, veut dire "peut agir" : aucun droit administrateur n'est demande
        $script:OuvertureSession = $false
        $script:MainForm = $null
        $script:NeedRestore = [bool]$Relaunched
        $script:CanSave = $true
        Set-DataDir ''
        try { Clear-AncienPoste } catch { }   # fichier ouvert : a la prochaine ouverture
        Initialize-DataFiles
        Import-Resources
        Import-Config
        Set-Theme
        Set-CouleursPoste
        $script:Cfg.PopupAvertissement = $false   # l'avertissement est montre dans la fenetre
        $script:AppName = T 'titre_utilisateur'
        [void][TemplateNative]::SetCurrentProcessExplicitAppUserModelID('InstallationPC.Utilisateur')
        Import-Icons
        if (-not (Test-Path -LiteralPath (Get-DossierScripts))) {   # reset complet, pas encore reinstalle
            if (-not $PremiereSession) { [void](Show-Msg (T 'poste_absent') -Warn) }
            $script:FenetreVue = $true
            return $false
        }
        if (-not (Lock-Session)) { if (-not $PremiereSession) { [void](Show-Msg (T 'deja_en_cours') -Warn) }; $script:FenetreVue = $true; return $false }
        if (-not $SansMiseAJour -and (Update-DepuisUtilisateur)) {
            if (Start-Copie -Options "-Utilisateur -SansMiseAJour$(if ($PremiereSession) { ' -PremiereSession' })") { $script:FenetreVue = $true; return $false }
        }
        Save-Config   # le fichier present evite la fenetre "premier lancement" de la template
        Import-RemoteList
        $script:Remote.SyncedVersion = $Version
        Save-RemoteList
        Import-Etat
        return $true
    }
}

# ######################################################################
#                            MODE MISE A JOUR
#  Lance avec -MiseAJour par la tache planifiee "Mise a jour du programme", en compte systeme et sans fenetre.
#  Un utilisateur peut demarrer la tache : ne jamais rien lire ici qu'il puisse choisir ou modifier.
#  Les adresses sont celles du programme ; tout reste dans le dossier du programme, en lecture seule pour lui.
# ######################################################################
# Commun aux deux modes sans fenetre : -MiseAJour et -Silencieux
if ($MiseAJour -or $Silencieux) {
    function Wait-Task($Task, [string]$Text) { return , ($Task.GetAwaiter().GetResult()) }
    function Show-Msg([string]$Text, [switch]$YesNo, [switch]$Warn) { return $false }
    function Add-LigneConsole([string]$Niveau, [string]$Texte) { }

    # Installe la derniere release si elle est plus recente. Retourne sa version, ou $null si rien n'a change.
    # L'adresse "latest" renvoie vers la release : pas de limite de demandes, contrairement a l'API de GitHub.
    function Update-Programme {
        $nouveau = "$SelfPath.new"
        $client = New-HttpClient 60
        try {
            $reponse = $client.GetAsync("$RepoUrl/releases/latest", [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
            try {
                [void]$reponse.EnsureSuccessStatusCode()
                $etiquette = $reponse.RequestMessage.RequestUri.Segments[-1]
            } finally { $reponse.Dispose() }
            $derniere = ConvertTo-Version $etiquette
            if (-not $derniere -or $derniere -le (ConvertTo-Version $Version)) { return $null }
            $adresse = "$RepoUrl/releases/download/$etiquette/$AppName$([System.IO.Path]::GetExtension($SelfPath))"
            [System.IO.File]::WriteAllBytes($nouveau, $client.GetByteArrayAsync($adresse).GetAwaiter().GetResult())
            $somme = $client.GetStringAsync("$adresse.sha256").GetAwaiter().GetResult()
            if ($somme -notmatch '\b[0-9A-Fa-f]{64}\b' -or $Matches[0] -ne (Get-Sha256 $nouveau)) { throw (T 'upd_bad_hash') }
            Test-Download $nouveau
            [System.IO.File]::Replace($nouveau, $SelfPath, "$SelfPath.bak")
            return $derniere
        } finally {
            $client.Dispose()
            Remove-Item -LiteralPath $nouveau -Force -ErrorAction SilentlyContinue
        }
    }

    function Import-Programme([string]$Nom) {
        $script:Session.Nom = $Nom
        Set-DataDir (Get-DossierProgramme)
        Import-Resources
        Import-Config
        $script:Strings = $script:Languages[$script:Cfg.Lang]
        $script:Etat = New-EtatMachine
    }

    # Derniere release, puis scripts et ressources du depot
    function Update-Tout {
        if (-not (Lock-Depot 5)) { return }   # occupe : le programme ouvert par un administrateur s'en charge
        try {
            Protect-Programme (Get-DossierProgramme)
            try {
                $nouvelle = Update-Programme
                if ($nouvelle) { Write-Journal 'OK' (T 'log_maj_programme' $Version, "$nouvelle") }
            } catch { Write-Journal 'ATTENTION' (T 'log_maj_echec' $_.Exception.GetBaseException().Message) }
            Sync-Depot
        } finally {
            Unlock-Depot
            Write-TextFile (Join-Path $script:DataDir 'maj.json') (@{ Fin = (Get-Date).ToString('s') } | ConvertTo-Json)
        }
    }
    $script:Session = Get-InfoSession
    $script:CanSave = $false
}

if ($MiseAJour) {
    if ($script:Session.Eleve -and (Get-DossierInstalle) -eq (Get-DossierProgramme)) {
        Import-Programme $NomTacheMaj
        Update-Tout
    }
    Remove-Item -LiteralPath $env:TEMP -Recurse -Force -ErrorAction SilentlyContinue
    exit
}

# ######################################################################
#                            MODE SILENCIEUX
#  Lance avec -Silencieux par la tache planifiee d'une GPO, en compte systeme : voir docs/DEPLOIEMENT-GPO.md.
#  Pour les PC deja configures : aucune phase, aucune fenetre.
#    Programme absent                : l'installe dans C:\sources\InstallationPC, puis lance la copie installee
#    Programme installe, PC termine  : met a jour, et remet ce qui manque (raccourcis, demarrage du profil Default, tache)
#    Preparation en cours            : ne touche a rien. La GPO arrive des l'entree dans le domaine, en phase 2.
#  Codes : 0 = fait ou rien a faire, 1 = erreur.
# ######################################################################
if ($Silencieux) {
    # Rubrique Deploiement de reglages.json, Dossier : une ligne par PC dans un partage, si un dossier est donne
    function Save-SuiviDeploiement([string]$Resultat) {
        foreach ($dossier in @((Get-DossierProgramme), (Get-DossierScripts))) {
            $partage = ''
            try { $partage = [string](Read-Json (Join-Path $dossier 'reglages.json')).Deploiement.Dossier } catch { }   # absent ou illisible
            if (-not $partage) { continue }
            $ligne = @([Environment]::MachineName, (Get-Date).ToString('yyyy-MM-dd HH:mm'), $Version, ($Resultat -replace '[\r\n;]+', ' ')) -join ';'
            try { [System.IO.File]::WriteAllText((Join-Path $partage "$([Environment]::MachineName).csv"), "$ligne`r`n", $Utf8Bom) }
            catch { Write-Journal 'ATTENTION' (T 'log_silencieux_echec' $_.Exception.GetBaseException().Message) }
            return
        }
    }

    # Le raccourci du profil Default est celui de la phase 4 : meme script
    function Invoke-DemarrageDefaut {
        $etape = Join-Path (Get-DossierEtapes 4) '045-mode-utilisateur.ps1'
        $env:IPC_RACINE = Get-DossierProgramme
        $env:IPC_DONNEES = $env:IPC_RESSOURCES = $script:DataDir
        $sortie = @(& $PowerShellExe -NoProfile -ExecutionPolicy Bypass -File $etape 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "045-mode-utilisateur : $($sortie -join ' ')" }
    }

    $code = 0
    try {
        if (-not $script:Session.Eleve) { throw 'droits administrateur requis' }
        # La GPO peut viser un serveur par erreur
        if ((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\ProductOptions').ProductType -ne 'WinNT') { throw 'Windows Server : rien n''est installe' }
        $installe = Get-DossierInstalle -Registre
        if ($installe -and $installe -eq (Get-DossierProgramme)) {
            Import-Programme 'Deploiement'
            $etat = Read-Etat (Get-CheminEtat)
            if (-not $etat -or -not $etat.Termine) { Write-Journal 'INFO' (T 'log_silencieux_prepa') }
            else {
                Update-Tout
                Import-Icons   # pour ecrire le fichier de l'icone
                Update-Raccourcis
                $menu = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) "$StartMenuName.lnk"
                if ($script:Cfg.StartMenuShortcut -and -not (Test-Path -LiteralPath $menu)) { Set-Shortcut $menu $SelfPath }
                Initialize-DossierTaches
                Register-TacheMaj
                Invoke-DemarrageDefaut
                Write-Journal 'OK' (T 'log_silencieux_ok' $Version)
                Save-SuiviDeploiement 'OK'
            }
        } elseif (-not $installe -and -not (Test-ResetEnAttente)) {   # reset complet : la fenetre d'installation est ouverte
            Set-DataDir (Get-DossierProgramme)   # seulement lu
            Import-Resources
            Import-Config
            $script:Strings = $script:Languages['fr']
            $ecarte = ''
            # Dossier inconnu du registre : son contenu peut venir d'un utilisateur. Il est garde sous un autre nom.
            if (Test-Path -LiteralPath $InstallFolder) {
                $ecarte = "$InstallFolder.ancien-$((Get-Date).ToString('yyyyMMdd-HHmmss'))"
                [System.IO.Directory]::Move($InstallFolder, $ecarte)
            }
            $refus = Get-RefusDossier $InstallFolder
            if ($refus) { throw (T $refus) }
            $copie = Install-Paquet $InstallFolder -DejaConfigure
            Set-DataDir $InstallFolder
            $script:Session.Nom = 'Deploiement'
            if ($ecarte) { Write-Journal 'ATTENTION' (T 'log_silencieux_ecarte' $ecarte) }
            Write-Journal 'OK' (T 'log_silencieux_installe' $Version, $InstallFolder)
            & $PowerShellExe -NoProfile -ExecutionPolicy Bypass -STA -File $copie -Relaunched -Silencieux
            $code = $LASTEXITCODE
        }   # installe ailleurs : la tache lance cette copie-la
    } catch {
        $code = 1
        $message = $_.Exception.GetBaseException().Message
        [Console]::Error.WriteLine($message)   # visible en lancant la commande a la main
        $installe = Get-DossierInstalle -Registre
        if ($script:Session.Eleve -and $installe) {
            Set-DataDir $installe
            Write-Journal 'ERREUR' (T 'log_silencieux_echec' $message)
            Save-SuiviDeploiement "ERREUR : $message"
        }
    }
    Remove-Item -LiteralPath $env:TEMP -Recurse -Force -ErrorAction SilentlyContinue
    exit $code
}

if (Initialize-Application) { $script:FenetreVue = $true; Start-Framework }
# Aucune fenetre, sans raison connue : montrer les erreurs au lieu de se fermer en silence
if (-not $script:FenetreVue -and -not $script:OuvertureSession -and $Error.Count) {
    $fichier = Join-Path $env:TEMP "$AppName-erreur.log"
    $lignes = @($Error | Select-Object -First 20 | ForEach-Object { "$_ $($_.InvocationInfo.PositionMessage)" })
    try { [System.IO.File]::WriteAllLines($fichier, [string[]](@("$AppName $Version, $(Get-Date)") + $lignes)) } catch { }
    [void](New-Object -ComObject WScript.Shell).Popup("$AppName n'a pas pu s'ouvrir.`n`n$($Error[0])`n`nDetails : $fichier", 0, $AppName, 16)
}
Stop-Sonnerie
if ($script:Mutex) { $script:Mutex.Dispose() }
