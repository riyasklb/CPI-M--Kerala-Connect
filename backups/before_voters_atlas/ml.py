import re
new={
'Lead':'മുൻതൂക്കം','Go first':'ആദ്യം പോകാൻ','Even':'ഒപ്പം','First 5':'ആദ്യ 5','Next 10':'അടുത്ത 10','Ahead':'മുന്നിൽ','In front':'മുന്നിൽ',
'voters noted':'രേഖപ്പെടുത്തിയ വോട്ടർമാർ','points ahead':'പോയിന്റ് മുന്നിൽ','tap one':'ഒന്നിൽ തൊടുക',
'places where house visits count most now':'ഇപ്പോൾ വീടുസന്ദർശനം ഏറ്റവും പ്രധാനമായ സ്ഥലങ്ങൾ',
'Tap a district to move in, then a constituency':'ജില്ലയിൽ തൊടുക, പിന്നെ മണ്ഡലത്തിൽ',
'Map of Kerala by constituency':'മണ്ഡലം തിരിച്ചുള്ള കേരള ഭൂപടം','No voter lists here yet':'ഇവിടെ വോട്ടർ പട്ടിക ആയിട്ടില്ല',
'Booth by booth':'ഓരോ ബൂത്തും','booths are under 20% visited':'ബൂത്തുകളിൽ സന്ദർശനം 20% ൽ താഴെ','Tap a booth to see it':'കാണാൻ ഒരു ബൂത്തിൽ തൊടുക',
'visited this week':'ഈ ആഴ്ച സന്ദർശിച്ചു','on last week':'കഴിഞ്ഞ ആഴ്ചയെക്കാൾ','Where to go first':'ആദ്യം എവിടെ പോകണം',
'Close contests with the most people still to meet or undecided':'ഒപ്പത്തിനൊപ്പമുള്ള, ഇനിയും കാണാനോ തീരുമാനിക്കാനോ ഏറെ പേരുള്ള മണ്ഡലങ്ങൾ',
'Share this list':'ഈ പട്ടിക പങ്കിടുക','House visits: go here first':'വീടുസന്ദർശനം: ആദ്യം ഇവിടെ','Demo data, not real numbers':'ഡെമോ വിവരം, യഥാർഥ കണക്കല്ല',
'Too few noted to compare':'താരതമ്യത്തിന് വേണ്ടത്ര വിവരമില്ല','Level':'ഒപ്പത്തിനൊപ്പം','Ahead by':'മുന്നിൽ','Behind by':'പിന്നിൽ','to visit':'കാണാനുണ്ട്',
'not visited yet':'ഇനിയും കാണാനുണ്ട്','Show 5':'5 എണ്ണം കാണിക്കുക','Show 15':'15 എണ്ണം കാണിക്കുക','Show less':'കുറച്ച് കാണിക്കുക','the week before':'അതിനു മുൻപത്തെ ആഴ്ച',
'When will we finish?':'എപ്പോൾ പൂർത്തിയാകും?','No full week of visits yet':'ഒരു ആഴ്ചയിലെ സന്ദർശനം പൂർത്തിയായിട്ടില്ല',
'At this pace, more than two years':'ഈ വേഗത്തിൽ രണ്ടു വർഷത്തിലേറെ','At this pace, every voter is visited by':'ഈ വേഗത്തിൽ എല്ലാ വോട്ടർമാരെയും കണ്ടുതീരുന്നത്:',
'this pace':'ഈ വേഗം','your plan':'നിങ്ങളുടെ പദ്ധതി','Finish by':'പൂർത്തിയാക്കേണ്ട തീയതി','weeks':'ആഴ്ച','visits a week, all Kerala':'ആഴ്ചയിൽ സന്ദർശനം, കേരളം മുഴുവൻ',
'a week in each booth':'ആഴ്ചയിൽ ഓരോ ബൂത്തിലും',"today's pace":'ഇപ്പോഴത്തെ വേഗത്തിന്റെ',
'Pace is the average of the last three full weeks. Moving the date saves nothing.':'കഴിഞ്ഞ മൂന്ന് ആഴ്ചയുടെ ശരാശരിയാണ് വേഗം. തീയതി മാറ്റിയാൽ ഒന്നും സേവ് ആകില്ല.',
'How the constituencies stand':'മണ്ഡലങ്ങളുടെ നില','Among voters noted on house visits. Not a forecast.':'വീടുസന്ദർശനത്തിൽ രേഖപ്പെടുത്തിയവരിൽ. പ്രവചനമല്ല.',
'Shows once a constituency has 50 voters noted.':'ഒരു മണ്ഡലത്തിൽ 50 പേരെ രേഖപ്പെടുത്തിയാൽ കാണിക്കും.',
'Each dot is a constituency. Tap one.':'ഓരോ കുത്തും ഒരു മണ്ഡലം. ഒന്നിൽ തൊടുക.','Voters noted so far':'ഇതുവരെ രേഖപ്പെടുത്തിയ വോട്ടർമാർ',
'From the voters list':'വോട്ടർ പട്ടികയിൽ നിന്ന്','From house visits':'വീടുസന്ദർശനത്തിൽ നിന്ന്','Only as people told us, never guessed':'ആളുകൾ പറഞ്ഞതു മാത്രം, ഊഹിച്ചതല്ല','Third gender':'മൂന്നാം ലിംഗം',
'branches working on voters':'ബ്രാഞ്ചുകൾ വോട്ടർമാരിൽ പ്രവർത്തിക്കുന്നു','Branches with a voter admin':'വോട്ടർ അഡ്മിൻ ഉള്ള ബ്രാഞ്ചുകൾ',
'See it committee by committee':'കമ്മിറ്റി തിരിച്ച് കാണുക','Weakest first, among voters noted':'കുറവുള്ളത് ആദ്യം, രേഖപ്പെടുത്തിയവരിൽ',
}
import glob
g=open('l10n/ml_strings_geo.dart',encoding='utf-8').read(); mlt=open('l10n/ml_strings.dart',encoding='utf-8').read()
def has(k):
    pat=r"(?m)(?:^\s*|,\s*)(?:'%s'|\"%s\")\s*:"%(re.escape(k.replace("'","\\'")),re.escape(k))
    return re.search(pat,g) or re.search(pat,mlt)
add=[(k,v) for k,v in new.items() if not has(k)]
print('already',[k for k in new if has(k)])
q=lambda s:"'"+s.replace("'","\\'")+"'" if "'" not in s else '"'+s+'"'
if add:
    a="final Map<String, String> geoExact = {\n"
    assert a in g
    g=g.replace(a,a+"  // Voters: the map, where to go first, the plan (22 Dec 2026)\n"+''.join("  %s: %s,\n"%(q(k),q(v)) for k,v in add),1)
    open('l10n/ml_strings_geo.dart','w',encoding='utf-8').write(g)
print(len(add),'added')
# any new-page string with no Malayalam
src=''.join(open('geography/voters/'+f,encoding='utf-8').read() for f in ['voter_atlas.dart','voter_state_overview.dart','state_voters_view.dart'])
keys=set(re.findall(r"tr\('((?:[^'\\]|\\.)*)'\)",src))|set(re.findall(r"(?<!m\.)Text\(\s*'([^'$]*)'",src))|set(re.findall(r"(?:title|label): '([^'$]*)'",src))
mlt+=g
print('NO ML:',[k for k in sorted(keys) if not has(k)])
