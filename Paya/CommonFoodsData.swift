import Foundation

// MARK: - Bundled common foods (about 270 world staples, plus ExtraFoodsData.swift)
//
// Per 100 g (or per 100 ml for drinks). Energy, protein, carbohydrate, fat and fibre are the
// typical USDA FoodData Central values (SR Legacy / Foundation, public domain). A few branded or
// mixed items (protein powder, protein bar, trail mix, nutella, pizza, burger, nuggets) are
// typical label values. NOT machine-verified against the live USDA site (see docs/design/18).
// Added after the first draft: every row is checked by tools/check_foods in the Linux test
// (4P + 4C + 9F must be close to kcal, portions must be sane).
//
// Row format (13 fields, "|" separated):
//   id|name|emoji|category|kcal|protein|carbs|fat|fiber|eachG|flags|portions|aliases
//   flags: L = liquid (ml), A = contains alcohol
//   portions: unit=grams;unit=grams  (first one is the default)
//   aliases: comma list, includes Azerbaijani, Turkish and Russian names
// Regional foods (AZ/TR/RU) are NOT here: they come from AzeFoodsData / TrFoodsData / RuFoodsData.

enum CommonFoodsData {
    static let rows = """
egg_boiled|Egg, boiled|🥚|Protein|155|12.6|1.1|10.6|0|50||egg=50;2 eggs=100|egg,eggs,boiled egg,hard boiled egg,yumurta,yumurta,яйцо,яйца,omelet
egg_fried|Egg, fried|🍳|Protein|196|13.6|0.8|14.8|0|46||egg=46|fried egg,fried eggs,sunny side up,qayganaq
egg_scrambled|Egg, scrambled|🍳|Protein|149|10|1.6|11|0|61||egg=61;cup=220|scrambled eggs,scrambled egg,omelette,omelet,omlet
egg_white|Egg white|🥚|Protein|52|10.9|0.7|0.2|0|33||white=33|egg whites,egg white
egg_yolk|Egg yolk|🥚|Protein|322|15.9|3.6|26.5|0|17||yolk=17|yolk,yolks
egg_quail|Quail egg|🥚|Protein|158|13|0.4|11.1|0|9||egg=9|quail eggs,bildircin yumurtasi
chicken_breast|Chicken breast, cooked|🍗|Protein|165|31|0|3.6|0|||breast=120;palm=100|chicken,chicken breast,grilled chicken,boiled chicken,toyuq,toyuq doshu,tavuk,tavuk gogsu,курица,куриная грудка,chicken fillet
chicken_breast_raw|Chicken breast, raw|🍗|Protein|120|22.5|0|2.6|0|||breast=170|raw chicken,raw chicken breast
chicken_thigh|Chicken thigh, cooked|🍗|Protein|209|26|0|10.9|0|||thigh=100|chicken thigh,chicken legs,chicken leg,drumstick
chicken_roast_skin|Chicken, roasted with skin|🍗|Protein|239|27.3|0|13.6|0|||serving=120|roast chicken,roasted chicken,fried chicken
chicken_liver|Chicken liver, cooked|🥩|Protein|167|24.5|0.9|6.5|0|||serving=85|liver,chicken liver,ciyer
turkey_breast|Turkey breast, cooked|🦃|Protein|135|30.1|0|0.7|0|||serving=100|turkey,hindi
beef_ground|Ground beef 85%, cooked|🥩|Protein|250|26|0|15|0|||patty=85;serving=100|ground beef,minced beef,beef mince,mince,qiyma,kıyma,фарш,beef patty
beef_steak|Beef steak, cooked|🥩|Protein|200|29|0|9|0|||steak=150;serving=100|steak,beef,beef steak,sirloin,mal eti,dana eti,говядина
lamb|Lamb, cooked|🍖|Protein|250|25.6|0|16|0|||serving=100|lamb,mutton,qoyun eti,kuzu,баранина
pork|Pork chop, cooked|🍖|Protein|220|28|0|11|0|||chop=120;serving=100|pork,pork chop,свинина
bacon|Bacon, cooked|🥓|Protein|541|37|1.4|42|0|8||slice=8|bacon,bacon strips
ham|Ham, sliced|🍖|Protein|145|20.9|1.5|5.5|0|28||slice=28|ham,deli ham,vetchina,sausage ham
sausage|Sausage, pork, cooked|🌭|Protein|330|18|2|27|0|25||link=25;sausage=60|sausage,sausages,sosis,колбаса,kolbasa
salami|Salami|🍖|Protein|336|21.7|2.4|26|0|23||slice=23|salami,sucuk,kielbasa
hotdog|Hot dog|🌭|Protein|290|10.4|4.2|26|0|45||hot dog=45|hot dog,hotdog,frankfurter,sosiska
jerky|Beef jerky|🥩|Protein|410|33.2|11|25.6|0|20||piece=20|jerky,beef jerky
tuna_water|Tuna, canned in water|🐟|Protein|116|25.5|0|0.8|0|||can=110;serving=85|tuna,canned tuna,ton baligi,ton balik,тунец
tuna_oil|Tuna, canned in oil|🐟|Protein|198|29|0|8.2|0|||can=110|tuna in oil
salmon|Salmon, cooked|🐟|Protein|206|22.1|0|12.4|0|||fillet=150;serving=100|salmon,som,somon,лосось,baked salmon,qızılbalıq,qizilbaliq
salmon_raw|Salmon, raw|🐟|Protein|208|20.4|0|13.4|0|||fillet=170|raw salmon
salmon_smoked|Salmon, smoked|🐟|Protein|117|18.3|0|4.3|0|28||slice=28|smoked salmon,lox
cod|Cod, cooked|🐟|Protein|105|22.8|0|0.9|0|||fillet=140|cod,white fish,fish,fish fillet,balik,balig,рыба,balıq,baliq
tilapia|Tilapia, cooked|🐟|Protein|128|26.2|0|2.7|0|||fillet=110|tilapia
trout|Trout, cooked|🐟|Protein|168|23.8|0|7.2|0|||fillet=140|trout,gizilbalig,alabalik,форель
carp|Carp, cooked|🐟|Protein|162|22.8|0|7.2|0|||fillet=150|carp,sazan,kutum
sardines|Sardines, canned in oil|🐟|Protein|208|24.6|0|11.5|0|||can=92|sardine,sardines
mackerel|Mackerel, cooked|🐟|Protein|262|23.8|0|17.8|0|||fillet=100|mackerel,skumbriya
shrimp|Shrimp, cooked|🍤|Protein|99|24|0.2|0.3|0|7||piece=7;serving=85|shrimp,shrimps,prawn,prawns,krevet,креветки
caviar|Caviar|🐟|Protein|264|24.6|4|17.9|0|||tbsp=16|caviar,black caviar,red caviar,ikra
tofu|Tofu, firm|🫘|Protein|144|15.8|2.8|8.7|2.3|||block=100;serving=100|tofu
tempeh|Tempeh|🫘|Protein|192|20.3|7.6|10.8|0|||serving=100|tempeh
whey|Whey protein powder|🥤|Protein|390|80|6|5|0|||scoop=30;serving=30|whey,protein powder,protein shake,whey protein,protein scoop
protein_bar|Protein bar|🍫|Protein|360|33|38|10|5|||bar=60|protein bar,bar
milk_whole|Milk, whole|🥛|Dairy|61|3.2|4.8|3.3|0||L|glass=250;cup=244|milk,whole milk,sud,sut,süd,süt,молоко,full fat milk
milk_2|Milk, 2%|🥛|Dairy|50|3.3|4.7|2|0||L|glass=250;cup=244|2% milk,semi skimmed milk,lowfat milk,reduced fat milk
milk_skim|Milk, skim|🥛|Dairy|34|3.4|5|0.1|0||L|glass=250;cup=245|skim milk,skimmed milk,nonfat milk,fat free milk
soy_milk|Soy milk, unsweetened|🥛|Dairy|33|2.9|1.7|1.8|0.4||L|glass=250;cup=243|soy milk,soya milk
almond_milk|Almond milk, unsweetened|🥛|Dairy|15|0.6|0.6|1.2|0.2||L|glass=250;cup=240|almond milk
oat_milk|Oat milk|🥛|Dairy|45|1|6.7|1.5|0.8||L|glass=250;cup=240|oat milk
yogurt_whole|Yogurt, plain|🥣|Dairy|61|3.5|4.7|3.3|0|||pot=150;cup=245;tbsp=15|yogurt,yoghurt,plain yogurt,qatiq,yogurt natural,yoğurt,йогурт,qatig
yogurt_greek|Greek yogurt, nonfat|🥣|Dairy|59|10.2|3.6|0.4|0|||pot=170;cup=245;tbsp=17|greek yogurt,greek yoghurt,strained yogurt,high protein yogurt
yogurt_greek_whole|Greek yogurt, whole|🥣|Dairy|97|9|4|5|0|||pot=170;cup=245|full fat greek yogurt
kefir|Kefir|🥛|Dairy|52|3.8|4.8|2|0||L|glass=250;cup=243|kefir,kefir drink,кефир
ayran|Ayran|🥛|Dairy|35|1.7|2.5|1.9|0||L|glass=250;bottle=300|ayran,doogh,dovga,айран
cottage_cheese|Cottage cheese|🥣|Dairy|84|11|4.3|2.3|0|||serving=110;cup=226;tbsp=14|cottage cheese,curd,tvorog,творог,süzme peynir,kəsmik,kesmik
cheddar|Cheddar cheese|🧀|Dairy|403|24.9|1.3|33.1|0|28||slice=28;cube=17|cheddar,cheese,cheese slice,pendir,peynir,сыр,hard cheese
mozzarella|Mozzarella|🧀|Dairy|300|22.2|2.2|22.4|0|28||slice=28;ball=125|mozzarella,mozarella
feta|Feta / white cheese|🧀|Dairy|264|14.2|4.1|21.3|0|||serving=30;cube=17|feta,white cheese,brynza,brinza,motal,motal pendiri,beyaz peynir,tulum,брынза
parmesan|Parmesan|🧀|Dairy|431|38.5|4.1|28.6|0|||tbsp=5|parmesan,parmigiano
cream_cheese|Cream cheese|🧀|Dairy|342|6.2|4.1|34.2|0|||tbsp=14;serving=30|cream cheese,philadelphia
ricotta|Ricotta|🧀|Dairy|174|11.3|3|13|0|||serving=62;tbsp=15|ricotta
halloumi|Halloumi|🧀|Dairy|321|21|2.2|25|0|||slice=30|halloumi,grilled cheese
butter|Butter|🧈|Fats|717|0.9|0.1|81.1|0|||tbsp=14;tsp=5;pat=5|butter,yag,tereyag,tereyagi,масло сливочное,kərə yağı
cream|Heavy cream|🥛|Dairy|340|2.8|2.8|36.1|0||L|tbsp=15;cup=238|cream,heavy cream,whipping cream,qaymaq,сливки
sour_cream|Sour cream|🫙|Dairy|198|2.4|4.6|19.4|0|||tbsp=12|sour cream,smetana,сметана
cond_milk|Condensed milk|🥫|Dairy|321|7.9|54.4|8.7|0|||tbsp=19|condensed milk
ice_cream|Ice cream, vanilla|🍨|Sweets|207|3.5|23.6|11|0.7|||scoop=66;cup=132|ice cream,dondurma,мороженое,gelato
rice_white|White rice, cooked|🍚|Grains|130|2.7|28.2|0.3|0.4|||cup=158;bowl=200;serving=150|rice,white rice,cooked rice,duyu,duyu plov,pirinc,pilaf rice,рис,steamed rice
rice_brown|Brown rice, cooked|🍚|Grains|123|2.7|25.6|1|1.6|||cup=195;bowl=200|brown rice
rice_dry|Rice, raw|🍚|Grains|365|7.1|80|0.7|1.3|||cup=185;serving=75|raw rice,dry rice,uncooked rice
pasta|Pasta, cooked|🍝|Grains|158|5.8|30.9|0.9|1.8|||cup=140;serving=200;bowl=220|pasta,spaghetti,macaroni,noodles,makaron,makarna,макароны,penne
pasta_whole|Whole wheat pasta, cooked|🍝|Grains|124|5.3|26.5|0.5|3.9|||cup=140;serving=200|whole wheat pasta,wholemeal pasta
pasta_dry|Pasta, dry|🍝|Grains|371|13|74.7|1.5|3.2|||serving=85|dry pasta,raw pasta,uncooked pasta
egg_noodles|Egg noodles, cooked|🍜|Grains|138|4.5|25|2.1|1.2|||cup=160|egg noodles
oats_dry|Oats, rolled (dry)|🥣|Grains|379|13.2|67.7|6.5|10.1|||cup=81;serving=40;tbsp=6|oats,rolled oats,oat flakes,dry oats,yulaf,овсянка,овсяные хлопья,oat
oatmeal|Oatmeal / porridge, cooked|🥣|Grains|71|2.5|12|1.5|1.7|||bowl=250;cup=234|oatmeal,porridge,oat porridge,cooked oats,yulaf ezmesi
bread_white|White bread|🍞|Grains|266|8.9|49.4|3.3|2.7|28||slice=28|bread,white bread,toast,toasted bread,chorek,corek,ekmek,хлеб,sandwich bread,loaf
bread_whole|Whole wheat bread|🍞|Grains|252|12.4|42.7|3.5|6|30||slice=30|whole wheat bread,wholemeal bread,brown bread,whole grain bread
bread_rye|Rye bread|🍞|Grains|259|8.5|48.3|3.3|5.8|32||slice=32|rye bread,black bread,ржаной хлеб
baguette|Baguette|🥖|Grains|274|9.6|55.7|2.9|2.4|||piece=50;serving=60|baguette,french bread,tendir chorek,lavash bread
pita|Pita bread|🫓|Grains|275|9.1|55.7|1.2|2.2|60||pita=60|pita,pitta,lavash,lavaş,лаваш,flatbread
tortilla|Flour tortilla|🫓|Grains|304|8.3|50.7|7.7|2.9|45||tortilla=45;wrap=60|tortilla,wrap,flour tortilla
bagel|Bagel|🥯|Grains|257|10|50.9|1.6|2.3|105||bagel=105|bagel
croissant|Croissant|🥐|Grains|406|8.2|45.8|21|2.6|57||croissant=57|croissant
quinoa|Quinoa, cooked|🥣|Grains|120|4.4|21.3|1.9|2.8|||cup=185|quinoa
bulgur|Bulgur, cooked|🥣|Grains|83|3.1|18.6|0.2|4.5|||cup=182|bulgur,bulgur pilaf
couscous|Couscous, cooked|🥣|Grains|112|3.8|23.2|0.2|1.4|||cup=157|couscous
buckwheat|Buckwheat, cooked|🥣|Grains|92|3.4|19.9|0.6|2.7|||cup=168;serving=150|buckwheat,qarabaqsa,karabuğday,гречка,гречневая каша,kasha,qarabaşaq,qarabasaq
barley|Barley, cooked|🥣|Grains|123|2.3|28.2|0.4|3.8|||cup=157|barley
millet|Millet, cooked|🥣|Grains|119|3.5|23.7|1|1.3|||cup=174|millet,пшено
cornflakes|Corn flakes|🥣|Grains|357|7|84|0.4|3.3|||bowl=40;cup=28;serving=30|corn flakes,cereal,cornflakes,breakfast cereal
granola|Granola|🥣|Grains|471|10.1|64.9|20.3|5.3|||serving=50;cup=122|granola,muesli
rice_cake|Rice cake|🍘|Grains|387|8.2|81.5|2.8|4.2|9||cake=9|rice cake,rice cakes
crackers|Crackers|🍘|Grains|421|9.5|74.1|8.8|2.8|3||cracker=3;serving=30|crackers,cracker,saltines
pretzels|Pretzels|🥨|Snacks|380|9.8|79.8|2.6|3.1|||handful=30|pretzel,pretzels
pancake|Pancake|🥞|Grains|227|6.4|28.3|10.1|1.2|77||pancake=77|pancake,pancakes,qatlama,blini,блины,crepe
flour|Wheat flour|🌾|Grains|364|10.3|76.3|1|2.7|||cup=125;tbsp=8|flour,wheat flour,un,мука
potato_boiled|Potato, boiled|🥔|Veg|87|1.9|20.1|0.1|1.8|170||potato=170;cup=156|potato,potatoes,boiled potato,kartof,kartoska,patates,картофель,картошка
potato_baked|Potato, baked|🥔|Veg|93|2.5|21.2|0.1|2.2|173||potato=173|baked potato
potato_mashed|Mashed potato|🥔|Veg|113|2|16.9|4.2|1.5|||cup=210;serving=150|mashed potato,mashed potatoes,pure,пюре
fries|French fries|🍟|Snacks|312|3.4|41|14.7|3.8|||small=71;medium=117;large=154;serving=117|fries,french fries,chips,kartof fri,patates kizartmasi,картофель фри
sweet_potato|Sweet potato, baked|🍠|Veg|90|2|20.7|0.2|3.3|114||potato=114|sweet potato,sweet potatoes,yam
chips|Potato chips|🥔|Snacks|536|7|52.9|34.6|4.8|||handful=28;bag=40|potato chips,crisps,lays,chips bag
popcorn|Popcorn|🍿|Snacks|387|12.9|77.8|4.5|14.5|||cup=8;bowl=20;bag=30|popcorn
pizza|Pizza, cheese|🍕|Meals|266|11|33|10|2.3|||slice=107;serving=107|pizza,pizza slice,piza,пицца
burger|Hamburger|🍔|Meals|254|13|30|9.5|1.2|||burger=110;serving=110|hamburger,burger,beef burger
cheeseburger|Cheeseburger|🍔|Meals|295|15|28|14|1.3|||burger=120;serving=120|cheeseburger,cheese burger
nuggets|Chicken nuggets|🍗|Meals|296|15|18|19|1|18||nugget=18;serving=100|nuggets,chicken nuggets
fried_rice|Fried rice|🍚|Meals|163|4.2|28|3.4|1|||cup=198;serving=200|fried rice
mac_cheese|Macaroni and cheese|🧀|Meals|164|6.9|20.4|6.2|1|||cup=200;serving=200|mac and cheese,macaroni cheese,mac n cheese
falafel|Falafel|🧆|Meals|333|13.3|31.8|17.8|4.9|17||piece=17;serving=85|falafel
sandwich_ham|Ham and cheese sandwich|🥪|Meals|260|13|26|11|1.5|||sandwich=150;serving=150|sandwich,ham sandwich,cheese sandwich,sendvic
lentils|Lentils, cooked|🫘|Legumes|116|9|20.1|0.4|7.9|||cup=198;serving=150|lentils,lentil,mercimek,merci,мерджимек,чечевица,red lentils,mərcimək
lentils_dry|Lentils, dry|🫘|Legumes|352|24.6|63.4|1.1|10.7|||serving=60;cup=192|dry lentils,raw lentils
chickpeas|Chickpeas, cooked|🫘|Legumes|164|8.9|27.4|2.6|7.6|||cup=164;serving=100|chickpeas,chickpea,nohut,noxud,нут,garbanzo
chickpeas_dry|Chickpeas, dry|🫘|Legumes|378|20.5|63|6|12.2|||serving=60|dry chickpeas
black_beans|Black beans, cooked|🫘|Legumes|132|8.9|23.7|0.5|8.7|||cup=172|black beans
kidney_beans|Kidney beans, cooked|🫘|Legumes|127|8.7|22.8|0.5|6.4|||cup=177;serving=100|kidney beans,beans,lobya,lobia,fasulye,фасоль,red beans
white_beans|White beans, cooked|🫘|Legumes|139|9.7|25|0.4|6.3|||cup=179|white beans,haricot beans
baked_beans|Baked beans, canned|🫘|Legumes|94|4.8|21|0.4|5.5|||cup=254;serving=130|baked beans
mung_beans|Mung beans, cooked|🫘|Legumes|105|7|19|0.4|7.6|||cup=202|mung beans,mash,maş,mash bean
edamame|Edamame, cooked|🫘|Legumes|121|11.9|8.9|5.2|5.2|||cup=155|edamame,soy beans
hummus|Hummus|🧆|Legumes|166|7.9|14.3|9.6|6|||tbsp=15;serving=60;cup=246|hummus,houmous
peas|Green peas, cooked|🫛|Veg|84|5.4|15.6|0.2|5.5|||cup=160|peas,green peas,noxud yashil,горошек
almonds|Almonds|🥜|Nuts|579|21.2|21.6|49.9|12.5|1.2||handful=28;almond=1.2|almonds,almond,badam,бадам,миндаль
walnuts|Walnuts|🌰|Nuts|654|15.2|13.7|65.2|6.7|4||handful=28;walnut=4|walnuts,walnut,qoz,ceviz,грецкий орех
hazelnuts|Hazelnuts|🌰|Nuts|628|15|16.7|60.8|9.7|1.4||handful=28;hazelnut=1.4|hazelnuts,hazelnut,findiq,fındık,фундук
cashews|Cashews|🥜|Nuts|553|18.2|30.2|43.9|3.3|1.6||handful=28;cashew=1.6|cashews,cashew,kesyu,kaju
pistachios|Pistachios|🥜|Nuts|560|20.2|27.2|45.3|10.6|0.6||handful=28;pistachio=0.6|pistachios,pistachio,fistiq,antep fıstığı,фисташки
peanuts|Peanuts|🥜|Nuts|567|25.8|16.1|49.2|8.5|1||handful=28;peanut=1|peanuts,peanut,yer fistigi,арахис,fıstıq,fistiq
peanut_butter|Peanut butter|🥜|Nuts|588|25|20|50|6|||tbsp=16;tsp=5|peanut butter,pb
trail_mix|Trail mix|🥜|Nuts|462|13.8|44.9|29.4|5.7|||handful=30|trail mix,nut mix,mixed nuts
sunflower_seeds|Sunflower seeds|🌻|Nuts|584|20.8|20|51.5|8.6|||tbsp=9;handful=30|sunflower seeds,seeds,gunebaxan,семечки
pumpkin_seeds|Pumpkin seeds|🎃|Nuts|559|30.2|10.7|49.1|6|||tbsp=9;handful=30|pumpkin seeds,pepitas,qabaq toxumu
chia|Chia seeds|🌱|Nuts|486|16.5|42.1|30.7|34.4|||tbsp=12|chia,chia seeds
flax|Flax seeds|🌱|Nuts|534|18.3|28.9|42.2|27.3|||tbsp=10|flax,flaxseed,linseed
tahini|Tahini|🥜|Nuts|595|17|21.2|53.8|9.3|||tbsp=15|tahini,sesame paste
choc_spread|Chocolate hazelnut spread|🍫|Sweets|539|6.3|57.5|30.9|3.4|||tbsp=19;tsp=6|nutella,chocolate spread,hazelnut spread
dark_choc|Dark chocolate|🍫|Sweets|598|7.8|45.9|42.6|10.9|10||square=10;bar=100|dark chocolate,chocolate,black chocolate,sekolad,cikolata,çikolata,шоколад
milk_choc|Milk chocolate|🍫|Sweets|535|7.7|59.4|29.7|3.4|10||square=10;bar=43|milk chocolate,chocolate bar
apple|Apple|🍎|Fruit|52|0.3|13.8|0.2|2.4|182||apple=182;slice=18|apple,apples,alma,elma,яблоко
banana|Banana|🍌|Fruit|89|1.1|22.8|0.3|2.6|118||banana=118|banana,bananas,banan,muz,банан
orange|Orange|🍊|Fruit|47|0.9|11.8|0.1|2.4|131||orange=131|orange,oranges,portagal,portakal,апельсин
mandarin|Mandarin / tangerine|🍊|Fruit|53|0.8|13.3|0.3|1.8|88||mandarin=88|mandarin,tangerine,naringi,mandalina,мандарин,clementine
grapefruit|Grapefruit|🍊|Fruit|42|0.8|10.7|0.1|1.6|||half=123|grapefruit,qreyfrut
lemon|Lemon|🍋|Fruit|29|1.1|9.3|0.3|2.8|58||lemon=58|lemon,limon,лимон
lime|Lime|🍋|Fruit|30|0.7|10.5|0.2|2.8|67||lime=67|lime
grapes|Grapes|🍇|Fruit|69|0.7|18.1|0.2|0.9|||cup=151;handful=80;bunch=100|grapes,grape,uzum,üzüm,виноград
strawberries|Strawberries|🍓|Fruit|32|0.7|7.7|0.3|2|12||cup=152;strawberry=12|strawberries,strawberry,cilek,çilek,клубника,земляника
blueberries|Blueberries|🫐|Fruit|57|0.7|14.5|0.3|2.4|||cup=148;handful=70|blueberries,blueberry,mellitz,yaban mersini,черника
raspberries|Raspberries|🍓|Fruit|52|1.2|11.9|0.7|6.5|||cup=123;handful=60|raspberries,raspberry,moruq,ahududu,малина
blackberries|Blackberries|🫐|Fruit|43|1.4|9.6|0.5|5.3|||cup=144|blackberries,blackberry,böğürtlen
cranberries|Cranberries|🍒|Fruit|46|0.5|12|0.1|3.6|||cup=100|cranberries,cranberry,клюква
cherries|Cherries|🍒|Fruit|63|1.1|16|0.2|2.1|8||cup=138;cherry=8;handful=70|cherries,cherry,albali,kiraz,вишня,черешня,sour cherry
mulberry|Mulberries|🫐|Fruit|43|1.4|9.8|0.4|1.7|||cup=140;handful=70|mulberry,mulberries,tut,dut,шелковица
watermelon|Watermelon|🍉|Fruit|30|0.6|7.6|0.2|0.4|||slice=286;cup=152|watermelon,garpiz,karpuz,арбуз
melon|Melon|🍈|Fruit|34|0.8|8.2|0.2|0.9|||slice=140;cup=177|melon,cantaloupe,gavalı,kavun,дыня
pear|Pear|🍐|Fruit|57|0.4|15.2|0.1|3.1|178||pear=178|pear,pears,armud,груша
peach|Peach|🍑|Fruit|39|0.9|9.5|0.3|1.5|150||peach=150|peach,peaches,seftali,şeftali,персик,şaftalı,shaftali
nectarine|Nectarine|🍑|Fruit|44|1.1|10.6|0.3|1.7|140||nectarine=140|nectarine
apricot|Apricot|🍑|Fruit|48|1.4|11.1|0.4|2|35||apricot=35;handful=105|apricot,apricots,erik,kayısı,абрикос
plum|Plum|🍑|Fruit|46|0.7|11.4|0.3|1.4|66||plum=66|plum,plums,alca,alça,erik,слива
pomegranate|Pomegranate seeds|🍎|Fruit|83|1.7|18.7|1.2|4|||cup=174;handful=60|pomegranate,pomegranate seeds,nar,нар,anar
kiwi|Kiwi|🥝|Fruit|61|1.1|14.7|0.5|3|69||kiwi=69|kiwi,kivi
mango|Mango|🥭|Fruit|60|0.8|15|0.4|1.6|||cup=165;mango=336|mango
pineapple|Pineapple|🍍|Fruit|50|0.5|13.1|0.1|1.4|||cup=165;slice=84|pineapple,ananas,ананас
papaya|Papaya|🥭|Fruit|43|0.5|11|0.3|1.7|||cup=145|papaya
fig|Fig|🍐|Fruit|74|0.8|19.2|0.3|2.9|50||fig=50|fig,figs,encir,incir,инжир
persimmon|Persimmon|🍊|Fruit|70|0.6|18.6|0.2|3.6|168||persimmon=168|persimmon,xurma,hurma,хурма
avocado|Avocado|🥑|Fruit|160|2|8.5|14.7|6.7|||avocado=170;half=85|avocado,avokado
coconut|Coconut, raw|🥥|Fruit|354|3.3|15.2|33.5|9|||piece=45|coconut
dates|Dates, medjool|🌴|Fruit|277|1.8|75|0.2|6.7|24||date=24;handful=60|dates,date,khurma,xurma dates,hurma date,финики
raisins|Raisins|🍇|Fruit|299|3.1|79.2|0.5|3.7|||handful=30;tbsp=10|raisins,kishmish,kişmiş,изюм,sultanas
dried_apricots|Dried apricots|🍑|Fruit|241|3.4|62.6|0.5|7.3|8||piece=8;handful=40|dried apricots,kuraga,kuru kayısı,курага
prunes|Prunes|🍑|Fruit|240|2.2|63.9|0.4|7.1|9.5||prune=9.5|prunes,dried plums,чернослив
dried_figs|Dried figs|🍐|Fruit|249|3.3|63.9|0.9|9.8|19||fig=19|dried figs
tomato|Tomato|🍅|Veg|18|0.9|3.9|0.2|1.2|123||tomato=123;cup=180|tomato,tomatoes,pomidor,domates,помидор,томат
cucumber|Cucumber|🥒|Veg|15|0.7|3.6|0.1|0.5|200||cucumber=200;slice=7|cucumber,cucumbers,xiyar,salatalik,огурец
lettuce|Lettuce, romaine|🥬|Veg|17|1.2|3.3|0.3|2.1|||cup=47;serving=50|lettuce,salad,green salad,salad greens,romaine,kahı,салат
carrot|Carrot|🥕|Veg|41|0.9|9.6|0.2|2.8|61||carrot=61;cup=128|carrot,carrots,yerkoku,havuc,havuç,морковь
onion|Onion|🧅|Veg|40|1.1|9.3|0.1|1.7|110||onion=110|onion,onions,sogan,soğan,лук,sogan
bell_pepper|Bell pepper, red|🫑|Veg|31|1|6|0.3|2.1|119||pepper=119|bell pepper,pepper,red pepper,bibər,biber,перец,capsicum
green_pepper|Green pepper|🫑|Veg|20|0.9|4.6|0.2|1.7|119||pepper=119|green pepper
broccoli|Broccoli, cooked|🥦|Veg|35|2.4|7.2|0.4|3.3|||cup=156;serving=100|broccoli,brokoli,брокколи
cauliflower|Cauliflower|🥦|Veg|25|1.9|5|0.3|2|||cup=107;serving=100|cauliflower,gulkaram,karnabahar,цветная капуста
cabbage|Cabbage|🥬|Veg|25|1.3|5.8|0.1|2.5|||cup=89;serving=100|cabbage,kelem,kelem,lahana,капуста
red_cabbage|Red cabbage|🥬|Veg|31|1.4|7.4|0.2|2.1|||cup=89|red cabbage
spinach|Spinach|🥬|Veg|23|2.9|3.6|0.4|2.2|||cup=30;handful=30|spinach,ispanaq,ıspanak,шпинат
kale|Kale|🥬|Veg|35|2.9|4.4|1.5|4.1|||cup=21|kale
zucchini|Zucchini|🥒|Veg|17|1.2|3.1|0.3|1|196||zucchini=196;cup=124|zucchini,courgette,kabak,кабачок
eggplant|Eggplant, cooked|🍆|Veg|35|0.8|8.7|0.2|2.5|||cup=99;serving=100|eggplant,aubergine,badimcan,bademcan,patlıcan,баклажан
mushrooms|Mushrooms|🍄|Veg|22|3.1|3.3|0.3|1|||cup=70;serving=70|mushroom,mushrooms,champignon,göbələk,mantar,грибы
green_beans|Green beans, cooked|🫛|Veg|35|1.9|7.9|0.3|3.2|||cup=125|green beans,string beans,lobya yashil,fasulye
corn|Sweet corn, cooked|🌽|Veg|96|3.4|21|1.5|2.4|||ear=90;cup=164|corn,sweet corn,qarqidali,misir,mısır,кукуруза
beetroot|Beetroot, cooked|🍠|Veg|44|1.7|10|0.2|2|||cup=170;serving=100|beetroot,beet,beets,chugundur,pancar,свекла
celery|Celery|🥬|Veg|16|0.7|3|0.2|1.6|40||stalk=40|celery,kereviz,сельдерей
garlic|Garlic|🧄|Veg|149|6.4|33|0.5|2.1|3||clove=3|garlic,sarimsaq,sarımsak,чеснок
pumpkin|Pumpkin, cooked|🎃|Veg|20|0.7|4.9|0.1|1.1|||cup=245|pumpkin,qabaq,balkabağı,тыква
asparagus|Asparagus, cooked|🥬|Veg|22|2.4|4.1|0.2|2|||cup=180;spear=16|asparagus
radish|Radish|🥬|Veg|16|0.7|3.4|0.1|1.6|4.5||radish=4.5|radish,turp,редис
leek|Leek|🥬|Veg|61|1.5|14.2|0.3|1.8|89||leek=89|leek
okra|Okra, cooked|🫛|Veg|33|1.9|7.5|0.2|3.2|||cup=160|okra,bamya
brussels|Brussels sprouts, cooked|🥦|Veg|36|2.6|7.1|0.5|2.6|||cup=156|brussels sprouts
artichoke|Artichoke, cooked|🥬|Veg|53|2.9|11.9|0.4|5.7|||artichoke=120|artichoke
spinach_cooked|Spinach, cooked|🥬|Veg|23|3|3.8|0.3|2.4|||cup=180|cooked spinach
olives|Olives|🫒|Veg|145|1|3.8|15.3|3.3|4||olive=4;handful=30|olives,olive,zeytun,zeytin,маслины,оливки
pickles|Pickled cucumber|🥒|Veg|11|0.3|2.3|0.2|1|65||pickle=65|pickles,pickle,gherkin,turshu,tursu,turşu,соленый огурец
sauerkraut|Sauerkraut|🥬|Veg|19|0.9|4.3|0.1|2.9|||cup=142;serving=50|sauerkraut,turshu kelem
parsley|Parsley|🌿|Veg|36|3|6.3|0.8|3.3|||tbsp=4|parsley,dill,herbs,cilantro,kövar,yashillik,зелень
guacamole|Guacamole|🥑|Fats|157|2|8.6|14.3|6.3|||tbsp=15;serving=50|guacamole
salsa|Salsa|🍅|Fats|36|1.5|7|0.2|1.9|||tbsp=16|salsa
olive_oil|Olive oil|🫒|Fats|884|0|0|100|0||L|tbsp=13.5;tsp=4.5|olive oil,oil,vegetable oil,sunflower oil,zeytun yagi,zeytinyağı,масло растительное,cooking oil
mayo|Mayonnaise|🥫|Fats|680|1|0.6|75|0|||tbsp=14;tsp=5|mayonnaise,mayo,mayonez,майонез
ketchup|Ketchup|🍅|Fats|101|1|27.4|0.1|0.3|||tbsp=17|ketchup,katchup,кетчуп
mustard|Mustard|🥫|Fats|60|3.7|5.8|3.3|4|||tsp=5;tbsp=15|mustard
soy_sauce|Soy sauce|🥫|Fats|53|8.1|4.9|0.6|0.8||L|tbsp=16;tsp=5|soy sauce
tomato_paste|Tomato paste|🍅|Fats|82|4.3|18.9|0.5|4.1|||tbsp=16|tomato paste,tomato puree,pomidor pastasi,salça
pasta_sauce|Pasta sauce|🍅|Fats|50|1.6|8.7|1.4|1.5|||serving=125;cup=250|pasta sauce,tomato sauce,marinara
honey|Honey|🍯|Sweets|304|0.3|82.4|0|0.2|||tbsp=21;tsp=7|honey,bal,мед,мёд
jam|Jam|🍯|Sweets|278|0.4|68.9|0.1|1.1|||tbsp=20;tsp=7|jam,marmalade,murebba,mürebba,варенье,джем,preserves,mürəbbə,murebbe
sugar|Sugar|🍬|Sweets|387|0|100|0|0|4||tsp=4;tbsp=12.5;cube=4|sugar,shekar,seker,şeker,сахар,sugar cube
cookie|Chocolate chip cookie|🍪|Sweets|488|5.8|64|24|2.6|16||cookie=16|cookie,cookies,biscuit,biscuits,печенье
cake|Cake with frosting|🍰|Sweets|370|4|55|15|1|||slice=80|cake,cake slice,tort,торт,pastry
cheesecake|Cheesecake|🍰|Sweets|321|5.5|25.5|22.5|0.4|||slice=125|cheesecake
apple_pie|Apple pie|🥧|Sweets|237|1.9|34|11|1.6|||slice=125|apple pie,pie
donut|Donut, glazed|🍩|Sweets|403|6|46|22|1.5|60||donut=60|donut,doughnut,donuts
muffin|Muffin|🧁|Sweets|377|5.7|54|15.6|1.5|75||muffin=75|muffin,cupcake
baklava|Baklava|🍯|Sweets|428|6.6|45|25|2.5|40||piece=40|baklava,pakhlava,paxlava,пахлава,baklawa
marshmallow|Marshmallow|🍬|Sweets|318|1.8|81|0.2|0.1|7||piece=7|marshmallow
water|Water|💧|Drinks|0|0|0|0|0||L|glass=250;bottle=500;cup=240|water,su,вода,still water,sparkling water,mineral water
coffee|Coffee, black|☕|Drinks|1|0.1|0|0|0||L|cup=240;mug=300;shot=30|coffee,black coffee,espresso,americano,qehve,qəhvə,kahve,кофе,turkish coffee,filter coffee
latte|Latte|☕|Drinks|55|3.1|4.6|2.8|0||L|cup=240;mug=350|latte,flat white,coffee with milk,milk coffee
cappuccino|Cappuccino|☕|Drinks|50|2.8|4.2|2.6|0||L|cup=180;mug=240|cappuccino
tea|Tea, unsweetened|🍵|Drinks|1|0|0.3|0|0||L|cup=240;armudu=120;glass=200;mug=300|tea,black tea,green tea,chay,çay,чай,herbal tea
orange_juice|Orange juice|🧃|Drinks|45|0.7|10.4|0.2|0.2||L|glass=248;cup=248;bottle=330|orange juice,juice,portagal sheyi,meyve suyu,сок
apple_juice|Apple juice|🧃|Drinks|46|0.1|11.4|0.1|0.2||L|glass=248;cup=248|apple juice
cola|Cola|🥤|Drinks|42|0|10.6|0|0||L|can=355;glass=250;bottle=500|cola,coke,pepsi,soda,fizzy drink,soft drink,lemonade,gazli su
energy_drink|Energy drink|🥤|Drinks|45|0|11|0|0||L|can=250;bottle=330|energy drink,red bull,monster
coconut_water|Coconut water|🥥|Drinks|19|0.7|3.7|0.2|1.1||L|cup=240;bottle=330|coconut water
choc_milk|Chocolate milk|🥛|Drinks|83|3.2|10.3|3.4|0.8||L|glass=250;cup=250|chocolate milk
beer|Beer|🍺|Drinks|43|0.5|3.6|0|0||LA|can=355;bottle=330;pint=568;glass=300|beer,lager,pivo,pivə,bira,пиво
wine_red|Red wine|🍷|Drinks|85|0.1|2.6|0|0||LA|glass=150;bottle=750|red wine,wine,sharab,şarap,вино
wine_white|White wine|🥂|Drinks|82|0.1|2.6|0|0||LA|glass=150;bottle=750|white wine,champagne,prosecco
spirits|Vodka / whisky / spirits|🥃|Drinks|231|0|0|0|0||LA|shot=42;glass=60|vodka,whisky,whiskey,rum,gin,brandy,cognac,spirits,araq,rakı
duck|Duck, roasted|🦆|Protein|337|19|0|28.4|0|||serving=100|duck,ordek,ördek,утка
beef_liver|Beef liver, cooked|🥩|Protein|175|27|5.3|4.7|0|||serving=85|beef liver,liver pate
crab|Crab, cooked|🦀|Protein|97|19.4|0|1.5|0|||serving=85|crab,krab
mussels|Mussels, cooked|🦪|Protein|172|23.8|7.4|4.5|0|||serving=85|mussels,midye
octopus|Octopus, cooked|🐙|Protein|164|29.8|4.4|2.1|0|||serving=85|octopus,squid,calamari
chicken_wings|Chicken wings, roasted|🍗|Protein|290|27|0|19.5|0|||wing=34;serving=100|chicken wings,wings,wing
goat_cheese|Goat cheese, soft|🧀|Dairy|264|18.5|0.1|21.1|0|||serving=28;slice=28|goat cheese,chevre
swiss|Swiss cheese|🧀|Dairy|380|27|5.4|28|0|28||slice=28|swiss cheese,emmental,gouda,edam
fruit_yogurt|Fruit yogurt|🥣|Dairy|99|4.9|18.6|1.4|0|||pot=150;cup=245|fruit yogurt,flavored yogurt,flavoured yoghurt
skyr|Skyr|🥣|Dairy|63|11|4|0.2|0|||pot=150|skyr,high protein quark,quark
polenta|Polenta, cooked|🌽|Grains|70|1.6|15|0.3|1.3|||cup=240|polenta,cornmeal porridge
rice_noodles|Rice noodles, cooked|🍜|Grains|108|0.9|25|0.2|1|||cup=176|rice noodles,pad thai noodles
corn_tortilla|Corn tortilla|🫓|Grains|218|5.7|44.6|2.9|6.3|25||tortilla=25|corn tortilla,taco shell
mixed_veg|Mixed vegetables, cooked|🥦|Veg|65|3.3|13.5|0.1|4|||cup=182;serving=100|mixed vegetables,vegetables,veggies,stir fry vegetables
ginger|Ginger|🫚|Veg|80|1.8|17.8|0.8|2|||tsp=2;tbsp=6|ginger
chili|Chili pepper|🌶️|Veg|40|1.9|8.8|0.4|1.5|45||pepper=45|chili,chilli,hot pepper,achi bibər,aci biber
applesauce|Applesauce, unsweetened|🍎|Fruit|42|0.2|11.3|0.1|1.2|||cup=244;serving=120|applesauce
lychee|Lychee|🍈|Fruit|66|0.8|16.5|0.4|1.3|10||lychee=10;cup=190|lychee,litchi
quince|Quince|🍐|Fruit|57|0.4|15.3|0.1|1.9|92||quince=92|quince,heyva,ayva,айва
feijoa|Feijoa|🥝|Fruit|55|1|13|0.6|6.4|40||feijoa=40|feijoa,feyxoa,фейхоа
lemonade|Lemonade|🍋|Drinks|40|0.1|10.4|0|0.1||L|glass=250;bottle=500|lemonade,limonad,лимонад
sports_drink|Sports drink|🥤|Drinks|26|0|6.5|0|0||L|bottle=500;glass=250|sports drink,gatorade,isotonic
diet_soda|Diet soda / zero cola|🥤|Drinks|0|0|0|0|0||L|can=355;glass=250;bottle=500|diet soda,diet coke,coke zero,zero cola,sugar free soda
tomato_juice|Tomato juice|🍅|Drinks|17|0.8|3.5|0.1|0.4||L|glass=243|tomato juice
pom_juice|Pomegranate juice|🧃|Drinks|54|0.2|13|0.3|0.1||L|glass=248|pomegranate juice,nar shirasi,nar suyu
carrot_juice|Carrot juice|🧃|Drinks|40|0.9|9.3|0.2|0.8||L|glass=236|carrot juice
grape_juice|Grape juice|🧃|Drinks|60|0.4|14.8|0.1|0.2||L|glass=253|grape juice
margarine|Margarine|🧈|Fats|717|0.2|0.7|80.5|0|||tbsp=14;tsp=5|margarine
coconut_oil|Coconut oil|🥥|Fats|862|0|0|100|0||L|tbsp=13.6;tsp=4.5|coconut oil
"""

    static let all: [CommonFood] = CommonFoodCatalog.parse(rows: rows + "\n" + ExtraFoodsData.rows)
}
