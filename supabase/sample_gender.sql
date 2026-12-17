-- Sample data only: gender for the made-up members, from their made-up names.
-- Real people (office bearers and test logins) are left as not recorded.
update public.members m
   set gender = case when x.first in ('Sreeja','Remya','Bindu','Divya','Mini','Reshmi','Jaseena','Prasanna','Latha','Nisha','Sindhu','Lekha','Ambika','Anjana','Beena','Deepa','Preetha','Maya','Sabitha','Jisha','Saritha','Jyothi','Sumayya','Neethu','Sobhana','Rasheeda','Smitha','Bincy','Athira','Shalini') then 'female' else 'male' end
  from (select id, (regexp_match(full_name, '([A-Za-z]+)$'))[1] first from public.members) x
 where x.id = m.id and m.is_demo and m.gender is null
   and x.first in ('Sreeja','Remya','Bindu','Divya','Mini','Reshmi','Jaseena','Prasanna','Latha','Nisha','Sindhu','Lekha','Ambika','Anjana','Beena','Deepa','Preetha','Maya','Sabitha','Jisha','Saritha','Jyothi','Sumayya','Neethu','Sobhana','Rasheeda','Smitha','Bincy','Athira','Shalini',
                   'Pradeep','Vinod','Sajeev','Sudheesh','Santhosh','Gopakumar','Unnikrishnan','Bijoy','Jayan','Ajith','Shinoj','Arun','Sanal','Sujith','Anil','Nizar','Manoj','Midhun','Anoop','Shaji','Sureshan','Shibu','Faisal','Haridas','Jomon','Rejith','Salim','Dileep','Harikumar','Vineeth');
