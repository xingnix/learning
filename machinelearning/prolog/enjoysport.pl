% =====================================================================
% enjoysport.pl
%
% A simple demo Prolog program for concept learning on the simplified
% "EnjoySport" task (cf. Tom Mitchell, Machine Learning, ch. 2).
%
% Instance:  enjoy(Sky, Wind, Forecast, Class)
%   Sky      : sun | cloudy | rain          (extensible)
%   Wind     : weak | strong
%   Forecast : change | same
%   Class    : p (positive) | n (negative)
%
% Target concept:  "enjoy sport or not".
%
% Originally the comment said:
%     "learned rules, the learning algorithm is not implemented"
% This version COMPLETES that: two learning algorithms are implemented
% in pure Prolog and the hand-written hypothesis is replaced by rules
% derived from the training data.
%
% ---------------------------------------------------------------------
% Hypothesis representation
%   A hypothesis is a list of constraints, one per attribute:
%       <attr1, attr2, attr3, ...>
%   Each constraint is one of:
%       a concrete attribute value   (e.g. weak)   matches only that value
%       any                          (Mitchell ?) matches ANY value
%       none                         (Mitchell empty set) matches NO value
%   Ordering (at_least_as_general, "at least as general as", Mitchell):
%       any   is the top    (most general):  any <= X
%       none  is the bottom (most specific): X <= none
%       v <= v for every concrete value v
%
% ---------------------------------------------------------------------
% Learning algorithms
%   learn_find_s(-Hypothesis)
%       Mitchell's FIND-S: start from the most specific hypothesis and
%       generalize minimally for each positive example; ignore negatives.
%       Output is the single most specific hypothesis consistent with all
%       positive examples.
%
%   learn_candidate_elimination(-S, -G)
%       Mitchell's Candidate Elimination / version space. Returns the
%       specific boundary S (most specific consistent hypotheses) and the
%       general boundary G (most general consistent hypotheses).
%       Equivalent to computing the whole version space of hypotheses
%       consistent with every training example and extracting its minimal
%       (S) and maximal (G) members.  S = [] / G = [] means the version
%       space is empty (inconsistent training data).
%
%   version_space(-VS)
%       The full list of hypotheses consistent with all training examples.
%
% ---------------------------------------------------------------------
% Classification
%   classify(+Instance, -Class)         Instance = [Sky,Wind,Forecast]
%   classify(+Sky,+Wind,+Forecast, -Class)
%       Class = p       if every hypothesis in the version space
%                       classifies Instance as positive
%             n         if no   hypothesis in the version space
%                       classifies Instance as positive
%             unknown   if the version space is empty (inconsistent
%                       training data) or is split (some say p, some n)
%
%   enjoy(+Sky,+Wind,+Forecast, -Class)
%       Original training facts still answer directly; for any other
%       (ground) instance the learned concept classifies it, outputting
%       p | n | unknown.
%
%   query2 / query3  : original demo queries, unchanged.
%   learn            : run both learning algorithms and print results.
%
% ---------------------------------------------------------------------
% Requires SWI-Prolog.
% =====================================================================


% ----------------------------- facts ---------------------------------
% training data (unchanged from the original program)

:- discontiguous(enjoy/4).
:- dynamic(enjoy/4).

enjoy(sun,weak,change,p).
enjoy(sun,weak,same,p).
enjoy(cloudy,weak,same,p).
enjoy(cloudy,strong,same,n).


% --------------------- attribute structure ---------------------------
% attribute_names(Names): one name per instance argument (used for arity)
attribute_names([sky, wind, forecast]).

num_attributes(N) :-
    attribute_names(Names),
    length(Names, N).

% attribute_values(+Index0, -Values): all concrete values seen for an
% attribute (0-based Index0) anywhere in the training data.
attribute_values(Index0, Values) :-
    training_examples(All),
    findall(V,
            ( member(ex(Inst,_Class), All),
              nth0(Index0, Inst, V) ),
            Vs0),
    sort(Vs0, Values).

% --------------------- training data extraction ----------------------
% training_examples(-Examples): list of ex(Instance, Class), Class p|n.
% Only genuine training facts are read (clause Body must be `true`),
% so learned/added rules are not mistaken for examples.
training_examples(Examples) :-
    findall(ex(Inst,Class),
            ( clause(enjoy(A,B,C,D), true),
              Inst = [A,B,C],
              ( D == p -> Class = p
              ; D == n -> Class = n
              ; fail )
            ),
            Examples).

positive_examples(Pos) :-
    training_examples(All),
    findall(I, member(ex(I,p), All), Pos).

negative_examples(Neg) :-
    training_examples(All),
    findall(I, member(ex(I,n), All), Neg).


% ----------------- hypothesis / constraint logic ---------------------

% constraint_satisfied(+Constraint, +Value)
constraint_satisfied(any, _Value).
constraint_satisfied(none, _Value) :- !, fail.   % empty set matches nothing
constraint_satisfied(V, X) :- V == X.

% satisfied(+Hypothesis, +Instance): every constraint holds
satisfied([], []).
satisfied([C|Cs], [X|Xs]) :-
    constraint_satisfied(C, X),
    satisfied(Cs, Xs).

% constraint_at_least_as_general(+G, +H): G at least as general as H
%   Mitchell order on constraints:
%       any  (?)    top    :  any <= X      (matches anything)
%       none (empty) bottom:  X   <= none   (matches nothing)
%       concrete value v        :  v <= v
constraint_at_least_as_general(any, _).     % any is top
constraint_at_least_as_general(_, none).    % none is bottom
constraint_at_least_as_general(V, V).       % reflexive

% at_least_as_general(+G, +H): hypothesis G at least as general as H
at_least_as_general(G, H) :- ag_list(G, H).
ag_list([], []).
ag_list([G|Gs], [H|Hs]) :-
    constraint_at_least_as_general(G, H),
    ag_list(Gs, Hs).

% strictly_more_specific(+A, +B): A strictly more specific than B
strictly_more_specific(A, B) :- at_least_as_general(B, A), A \== B.
% strictly_more_general(+A, +B): A strictly more general than B
strictly_more_general(A, B) :- at_least_as_general(A, B), A \== B.

% consistent(+Hypothesis, +Example)
consistent(H, ex(I,p)) :- satisfied(H, I).        % positive: must match
consistent(H, ex(I,n)) :- \+ satisfied(H, I).     % negative: must not match

% ------------------------- empty / full ------------------------------
empty_hypothesis(0, []).
empty_hypothesis(N, [none|Rest]) :-
    N > 0, N1 is N - 1,
    empty_hypothesis(N1, Rest).

full_hypothesis(0, []).
full_hypothesis(N, [any|Rest]) :-
    N > 0, N1 is N - 1,
    full_hypothesis(N1, Rest).


% =====================================================================
% FIND-S  (Mitchell, Fig. 2.2)
% =====================================================================
learn_find_s(Hypothesis) :-
    positive_examples(Pos),
    num_attributes(N),
    empty_hypothesis(N, H0),
    find_s(Pos, H0, Hypothesis).

find_s([], H, H).
find_s([X|Xs], H, Hyp) :-
    generalize_to_cover(X, H, H1),
    find_s(Xs, H1, Hyp).

% generalize_to_cover(+Instance, +HypIn, -HypOut):
%   minimally generalize each constraint so the positive instance is covered
generalize_to_cover(X, H, H1) :- gc_list(H, X, H1).

gc_list([], [], []).
gc_list([C|Cs], [Xi|Xis], [C1|C1s]) :-
    gc_constraint(C, Xi, C1),
    gc_list(Cs, Xis, C1s).

gc_constraint(none, Xi, Xi).                                   % empty -> concrete
gc_constraint(any, _Xi, any).                                  % already most general
gc_constraint(C, Xi, C)   :- C \== any, C \== none, C == Xi.   % match: keep
gc_constraint(C, _Xi, any) :- C \== any, C \== none.           % conflict: -> any


% =====================================================================
% Candidate Elimination  (Mitchell, Fig. 2.3)
%   Compute version space, extract specific / general boundaries.
% =====================================================================

% hypothesis space H: cartesian product over per-attribute
%   (observed values ++ [any]);  `none` is only ever created implicitly,
%   a `none` hypothesis can never be consistent when positives exist.
hypothesis_space(Space) :-
    num_attributes(N),
    ( N > 0 -> N1 is N - 1 ; N1 = 0 ),
    findall(Choices,
            ( between(0, N1, I),
              attribute_choices(I, Choices) ),
            ChoicesList),
    cartesian(ChoicesList, Space).

attribute_choices(Index0, Choices) :-
    attribute_values(Index0, Values),
    append(Values, [any], Choices).

cartesian([], [[]]).
cartesian([C|Cs], Products) :-
    cartesian(Cs, Rest),
    findall([X|R], ( member(X, C), member(R, Rest) ), Products).

% version_space(-VS): all hypotheses consistent with every training example
version_space(VS) :-
    training_examples(All),
    hypothesis_space(Space),
    findall(H,
            ( member(H, Space),
              forall(member(E, All), consistent(H, E)) ),
            VS).

learn_candidate_elimination(S, G) :-
    version_space(VS),
    specific_boundary(VS, S),
    general_boundary(VS, G).

% specific boundary: minimal (most specific) members of the version space
specific_boundary(VS, S) :-
    findall(H,
            ( member(H, VS),
              \+ ( member(Other, VS),
                   Other \== H,
                   strictly_more_specific(Other, H) ) ),
            S).

% general boundary: maximal (most general) members of the version space
general_boundary(VS, G) :-
    findall(H,
            ( member(H, VS),
              \+ ( member(Other, VS),
                   Other \== H,
                   strictly_more_general(Other, H) ) ),
            G).


% =====================================================================
% Classification using the learned concept
% =====================================================================
classify(Instance, Class) :-
    version_space(VS),
    classify_vs(VS, Instance, Class).

classify(Sky, Wind, Forecast, Class) :-
    classify([Sky, Wind, Forecast], Class).

% classify_vs(+VersionSpace, +Instance, -Class): p | n | unknown
classify_vs([], _Instance, unknown).                 % empty version space
classify_vs(VS, Instance, Class) :-
    VS \== [],
    ( forall(member(H, VS), satisfied(H, Instance)) ->
        Class = p                                    % every hypothesis says p
    ; \+ ( member(H, VS), satisfied(H, Instance) ) ->
        Class = n                                    % no hypothesis says p
    ;   Class = unknown                              % version space split
    ).


% --------------- original predicate, now learning-driven --------------
% (training facts above answer first; otherwise classify the new case)
enjoy(A, B, C, PN) :-
    classify([A, B, C], PN).


% =====================================================================
% Convenience entry points
% =====================================================================
learn :-
    learn_find_s(FindS),
    learn_candidate_elimination(S, G),
    version_space(VS),
    format('~n=== enjoysport: learned concept ===~n', []),
    format('FIND-S hypothesis (most specific, consistent with positives):~n  ~w~n', [FindS]),
    format('Candidate Elimination:~n  specific boundary S = ~w~n  general  boundary G = ~w~n', [S, G]),
    length(VS, VS_len),
    format('version space size    = ~d~n', [VS_len]),
    print_version_space(VS).

print_version_space([]).
print_version_space([H|Hs]) :-
    format('  ~w~n', [H]),
    print_version_space(Hs).


% --------------------- original queries (unchanged) ------------------
query2 :- enjoy(cloudy,weak,change,PN), write(PN).
%query2.

query3 :- enjoy(cloudy,strong,change,PN), write(PN).
%query3.







%%   已完成。enjoysport.pl 原本是 Mitchell《Machine Learning》经典的简化 EnjoySport 概念学习示例，只有 4 条训练样本 enjoy(Sky, Wind, Forecast, p/n)，而注释写着"learning algorithm is not implemented"，规则 B=weak,D=p + 兜底 D=n 是硬编码的。现在已把功能补全，用纯 Prolog 实现了真正的概念学习，并保持原有接口不变。
%%   
%%   补充的内容
%%   假设表示
%%   
%%   假设 = 每个属性一个约束的列表 [C1,C2,C3]，约束为：具体值 / any（Mitchell ?，任意）/ none（Mitchell ∅，空集）。
%%   Mitchell 泛化序 at_least_as_general/2：any 为最大，none 为最小，v≤v。（注：我最初把序方向写反过，已修正并用多成员 version space 回归测试验证 S/G 边界。）
%%   学习算法（你选了两者都要）
%%   
%%   learn_find_s(-Hyp)：Mitchell FIND-S。从最特殊 <none,none,none> 出发，对每个正例最小泛化、忽略负例，输出最特殊且与正例一致的假设。
%%   learn_candidate_elimination(-S,-G)：Mitchell Candidate Elimination / version space。枚举假设空间（每属性：观测值 ∪ any 的笛卡尔积），保留与所有正例一致、不被任何负例命中的假设，取最小集 S（特殊边界）与最大集 G（一般边界）；S=[]/G=[] 表示 version space 为空（训练数据自相矛盾）。
%%   version_space(-VS)：返回全部一致假设。
%%   分类（你选了 p / n / unknown）
%%   
%%   classify(+Instance,-Class)、classify(+Sky,+Wind,+Forecast,-Class)：
%%   p：version space 中每个假设都判正；
%%   n：没有假设判正；
%%   unknown：version space 为空或内部分歧。
%%   enjoy/4：原 4 条事实原样保留、优先作答；其余 ground 实例走 classify 输出 p|n|unknown。移除了硬编码的 B=weak,D=p 规则，改为由学习结果推出。
%%   query2 / query3：原样保留。
%%   learn/0：运行两种学习算法并打印假设、S/G、version space。
%%   加了 :- discontiguous(enjoy/4). 和 :- dynamic(enjoy/4).（可运行时增删样本；训练样本抽取只认 Body=true 的事实，不会把学到的规则误当样本）。
%%   在本数据上学到什么
%%   四条样本（正例 sun/weak/change、sun/weak/same、cloudy/weak/same；负例 cloudy/strong/same）学到的概念是 [any,weak,any]（"只要 wind=weak 即 enjoy"，与原硬编码 B=weak,D=p 等价）：FIND-S=[any,weak,any]，S=G=[[any,weak,any]]，version space 大小 1。
%%   
%%   验证（SWI-Prolog 实测）
%%   query2 → p，query3 → n，无警告；
%%   原 4 条事实 p p p n 原样可查；
%%   classify(cloudy,weak,change,_)→p，classify(cloudy,strong,change,_)→n，enjoy(cloudy,weak,change,_)→p，enjoy(cloudy,strong,same,_)→n；
%%   单正例无负例时 version space 8 成员，S=[sun,weak,change]、G=[any,any,any]、未见组合→unknown；
%%   自相矛盾数据→vs=[]、S=G=[]、unknown。
%%   用法
%%   swipl
%%   ?- consult('enjoysport.pl').
%%   ?- learn.                                  % 跑 FIND-S + Candidate Elimination
%%   ?- learn_find_s(H).                        % H = [any,weak,any]
%%   ?- learn_candidate_elimination(S,G).       % S = G = [[any,weak,any]]
%%   ?- version_space(VS).
%%   ?- classify(cloudy,weak,change,C).         % C = p
%%   ?- classify(rain,strong,same,C).           % C = n
%%   ?- enjoy(cloudy,weak,change,PN).           % PN = p
%%   ?- query2.                                 % p
%%   ?- query3.                                 % n
%%   或 swipl -g "consult('enjoysport.pl'), learn, query2, nl, query3, nl, halt" enjoysport.pl。
%%   
%%   修改的文件：enjoysport.pl。回归测试脚本放在 /tmp/opencode/，未影响工程。
%%   
%%   一点说明：本简化版只用 3 个属性（Sky/Wind/Forecast），目标 p=enjoy/n=not。FIND-S 按 Mitchell 本身不保证排除负例；而 classify 用的是 Candidate Elimination 的 version space，更稳健，这点与原程序输出一致。
%%   
